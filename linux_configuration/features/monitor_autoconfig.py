#!/usr/bin/env python3
"""Keep every connected monitor at its best mode, re-applied on hotplug.

Runs as the ``monitor-autoconfig`` systemd user service (installed by
``setup_monitor_autoconfig.sh``). It listens for X RandR output-change
events instead of a udev rule: no root, nothing in /etc, and a systemd
unit cannot be (re)started from a udev ``change`` event reliably.

Usage:
    monitor_autoconfig.py              # apply now, then watch for hotplug
    monitor_autoconfig.py --once       # apply now and exit
    monitor_autoconfig.py --dry-run    # print the xrandr command only
    monitor_autoconfig.py --max-rate HDMI-1=60   # cap one output's refresh
    monitor_autoconfig.py --recheck    # ask every dialog check again, at once
"""

from __future__ import annotations

import argparse
import hashlib
import importlib
import json
import os
from pathlib import Path
import subprocess
import sys
import time
from typing import TYPE_CHECKING, Protocol

from monitor_layout import choose, fallback, parse_xrandr, plan
from monitor_verify import aux_for, verify

if TYPE_CHECKING:
    from collections.abc import Callable

    from monitor_layout import Mode, Output

# Xlib.ext.randr.RROutputChangeNotifyMask; fires on connect and disconnect.
# CRTC events are left out on purpose: they fire on every mode switch, so
# listening to them would undo a game's or kuhy's own deliberate xrandr change.
OUTPUT_CHANGE_MASK = 4
# A freshly plugged monitor can take a moment before its EDID modes show up.
SETTLE_SECONDS = 1.0
# How many settle periods to wait for a connected monitor to list any mode.
MODE_TRIES = 5
# At boot the user manager starts this unit while LightDM's greeter still owns
# :0, so X refuses us until kuhy logs in. Wait for that instead of exiting:
# exiting burned the restart limit in 15 s on 2026-11-12 and left DP-2 dark.
CONNECT_WAIT = 2.0
# Passed dialog checks live here. $XDG_RUNTIME_DIR is tmpfs, so a reboot empties
# it and every monitor is asked once again on the next boot.
PASSES_FILE = "monitor-autoconfig-passes.json"


class _Root(Protocol):
    """Root window: takes the RandR event mask."""

    def xrandr_select_input(self, mask: int) -> object:
        """Subscribe to RandR events."""


class _Screen(Protocol):
    """Screen: exposes its root window."""

    root: _Root


class Display(Protocol):
    """The slice of ``Xlib.display.Display`` the watcher uses."""

    def screen(self) -> _Screen:
        """Default screen; its ``root`` window takes the event mask."""

    def next_event(self) -> object:
        """Block until the next X event arrives."""

    def pending_events(self) -> int:
        """Number of events already queued."""

    def xrandr_query_version(self) -> object:
        """RandR version handshake."""


def _run(argv: list[str]) -> str:
    """Run a command, return stdout; raise on non-zero exit."""
    return subprocess.run(argv, check=True, capture_output=True, text=True).stdout


def _settle() -> None:
    """Give a just-plugged monitor time to publish its EDID modes."""
    time.sleep(SETTLE_SECONDS)


def _query(
    run: Callable[[list[str]], str], settle: Callable[[], None], tries: int
) -> list[Output]:
    """Query xrandr, re-asking while a connected monitor still lists no mode."""
    outputs = parse_xrandr(run(["xrandr", "--query"]))
    for _ in range(tries - 1):
        if all(o.modes for o in outputs if o.connected):
            break
        settle()
        outputs = parse_xrandr(run(["xrandr", "--query"]))
    return outputs


def _log(line: str) -> None:
    sys.stdout.write(line + "\n")
    sys.stdout.flush()


class Passes:
    """Dialog checks that passed, keyed by output, EDID hash, size and rate.

    Kept in memory, and in ``path`` when one is given, so a watcher restarted
    within the boot still knows them. ``recheck`` (``--recheck``) asks every
    check again; the results are still recorded, so a mode that now fails is
    forgotten and one that passes is kept.
    """

    def __init__(self, path: Path | None, *, recheck: bool = False) -> None:
        """Load what an earlier watcher saved at ``path``, if anything."""
        self.path = path
        self.recheck = recheck
        self._seen = self._load()

    def _load(self) -> set[str]:
        """Keys saved earlier this boot; an absent or unreadable file gives none."""
        if self.path is None:
            return set()
        try:
            return set(json.loads(self.path.read_text()))
        except OSError, TypeError, ValueError:
            return set()

    def _save(self) -> None:
        """Write the keys; a failed write is reported, never fatal."""
        if self.path is None:
            return
        try:
            self.path.write_text(json.dumps(sorted(self._seen)))
        except OSError as error:
            sys.stderr.write(f"cannot save passes to {self.path}: {error}\n")

    def known(self, key: str | None) -> bool:
        """Whether ``key`` passed before, so its dialog may be skipped."""
        return key is not None and not self.recheck and key in self._seen

    def record(self, key: str | None, *, passed: bool) -> None:
        """Remember ``key`` as passed or forget it; ``None`` is never remembered."""
        if key is None:
            return
        if passed:
            self._seen.add(key)
        else:
            self._seen.discard(key)
        self._save()


def _edid_hex(props: str, output: str) -> str:
    """EDID hex of ``output`` in ``xrandr --prop`` text; ``""`` if it has none."""
    section = ""
    in_edid = False
    digits: list[str] = []
    for line in props.splitlines():
        if not line.startswith((" ", "\t")):
            section = line.split(" ", 1)[0]
            in_edid = False
        elif line.strip() == "EDID:":
            in_edid = section == output
        elif in_edid and line.startswith("\t\t"):
            digits.append(line.strip())
        else:
            in_edid = False
    return "".join(digits)


def _remembered_key(
    run: Callable[[list[str]], str], output: str, mode: Mode
) -> str | None:
    """Key a passed check is remembered under; ``None`` if it must not be.

    Only dialog checks are remembered. A DisplayPort output with an AUX channel
    is checked silently over DPCD on every mode set, so it is never skipped. A
    monitor whose EDID xrandr cannot show cannot be told apart, so it is not
    skipped either.
    """
    if aux_for(output) is not None:
        return None
    try:
        props = run(["xrandr", "--prop"])
    except subprocess.CalledProcessError:
        return None
    edid = _edid_hex(props, output)
    if not edid:
        return None
    digest = hashlib.sha256(edid.encode()).hexdigest()
    return f"{output} {digest} {mode.size} {mode.rate}"


def _passes_path() -> Path | None:
    """``PASSES_FILE`` under ``$XDG_RUNTIME_DIR``; ``None`` keeps passes in memory."""
    runtime = os.environ.get("XDG_RUNTIME_DIR")
    return Path(runtime, PASSES_FILE) if runtime else None


def apply_once(  # noqa: PLR0913, PLR0917  # every knob is injected for tests
    primary: str | None,
    run: Callable[[list[str]], str] = _run,
    settle: Callable[[], None] = _settle,
    tries: int = MODE_TRIES,
    caps: dict[str, float] | None = None,
    check: Callable[[str, str, str], bool] | None = None,
    passes: Passes | None = None,
) -> bool:
    """Apply the best layout; return whether xrandr had to change anything.

    Every output switched to a rate above its safe floor is verified
    (``monitor_verify``); one that fails gets capped at the next slower rate
    in ``caps`` and the layout is re-applied, until all pass or sit at the
    floor. ``caps`` is mutated so later hotplugs remember the step-down.
    ``check`` defaults to ``monitor_verify.verify``, looked up per call.
    A dialog check that already passed (``passes``) is skipped and logged.
    """
    caps = {} if caps is None else caps
    check = check or verify
    passes = Passes(None) if passes is None else passes
    changed = False
    while True:
        outputs = _query(run, settle, tries)
        args = plan(outputs, primary, caps)
        if not args:
            return changed
        run(["xrandr", *args])
        _log(" ".join(["applied: xrandr", *args]))
        changed = True
        x = 0
        failed = False
        for output, mode in choose(outputs, primary, caps):
            slower = fallback(output, mode)
            geometry = f"{mode.size}+{x}+0"
            x += mode.width
            if output.current == mode or slower is None:
                continue
            key = _remembered_key(run, output.name, mode)
            if passes.known(key):
                _log(
                    f"skipped check: {output.name} {mode.size}@{mode.rate}, "
                    "passed earlier this boot"
                )
                continue
            if check(output.name, geometry, f"{mode.rate} Hz"):
                passes.record(key, passed=True)
                _log(f"verified: {output.name} {mode.size}@{mode.rate}")
                continue
            passes.record(key, passed=False)
            _log(f"not shown: {output.name} @{mode.rate}, trying {slower.rate}")
            caps[output.name] = float(slower.rate)
            failed = True
            break
        if not failed:
            return changed


def _safe_apply(
    primary: str | None,
    run: Callable[[list[str]], str],
    settle: Callable[[], None],
    caps: dict[str, float] | None,
    passes: Passes | None,
) -> None:
    """Apply, but log a failed xrandr instead of dying.

    One bad monitor must not stop every later hotplug from being handled.
    """
    try:
        apply_once(primary, run, settle, caps=caps, passes=passes)
    except subprocess.CalledProcessError as error:
        sys.stderr.write(f"xrandr failed ({error.returncode}): {error.stderr}\n")


def _open_display(sleep: Callable[[float], None] = time.sleep) -> Display:
    """Connect to ``$DISPLAY``, waiting as long as X refuses (greeter, no login).

    Xlib is imported lazily so the tests never need it.
    """
    xlib_display = importlib.import_module("Xlib.display")
    refused = importlib.import_module("Xlib.error").DisplayConnectionError
    while True:
        try:
            display: Display = xlib_display.Display()
        except refused:
            sleep(CONNECT_WAIT)
        else:
            return display


def watch(
    primary: str | None,
    display: Display | None = None,
    run: Callable[[list[str]], str] = _run,
    settle: Callable[[], None] = _settle,
    caps: dict[str, float] | None = None,
    passes: Passes | None = None,
) -> None:
    """Apply now, then once per burst of RandR output events, forever."""
    # One dict for the watcher's life: a step-down sticks across hotplugs.
    caps = {} if caps is None else caps
    # Likewise the passes: a monitor back on a mode it passed is not asked again.
    passes = Passes(None) if passes is None else passes
    display = display or _open_display()
    # Without announcing RandR >= 1.2 the server never sends output events.
    display.xrandr_query_version()
    display.screen().root.xrandr_select_input(OUTPUT_CHANGE_MASK)
    _safe_apply(primary, run, settle, caps, passes)
    while True:
        display.next_event()
        settle()
        # Our own xrandr call and multi-output plugs emit several events;
        # drain them so one burst costs one re-plan.
        while display.pending_events():
            display.next_event()
        _safe_apply(primary, run, settle, caps, passes)


def _cap(text: str) -> tuple[str, float]:
    """Parse ``OUTPUT=HZ`` (``HDMI-1=60``) for ``--max-rate``."""
    name, sep, rate = text.partition("=")
    try:
        hertz = float(rate)
    except ValueError:
        hertz = 0.0
    if not (sep and name and hertz > 0):
        msg = f"expected OUTPUT=HZ, e.g. HDMI-1=60, got {text!r}"
        raise argparse.ArgumentTypeError(msg)
    return name, hertz


def main(argv: list[str] | None = None, run: Callable[[list[str]], str] = _run) -> int:
    """CLI entry point."""
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument(
        "--primary", default=None, help="leftmost primary (default: biggest)"
    )
    parser.add_argument(
        "--max-rate",
        type=_cap,
        action="append",
        default=[],
        metavar="OUTPUT=HZ",
        help="never run OUTPUT faster than HZ (repeatable)",
    )
    parser.add_argument(
        "--recheck",
        action="store_true",
        help="ask again for every dialog check, ignoring passes kept this boot",
    )
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--once", action="store_true", help="apply and exit")
    mode.add_argument("--dry-run", action="store_true", help="print, change nothing")
    args = parser.parse_args(argv)
    caps = dict(args.max_rate)
    passes = Passes(_passes_path(), recheck=args.recheck)
    if args.dry_run:
        planned = plan(_query(run, _settle, MODE_TRIES), args.primary, caps)
        sys.stdout.write(" ".join(["xrandr", *planned]) + "\n")
    elif args.once:
        apply_once(args.primary, run, caps=caps, passes=passes)
    else:
        watch(args.primary, caps=caps, passes=passes)
    return 0


if __name__ == "__main__":
    sys.exit(main())
