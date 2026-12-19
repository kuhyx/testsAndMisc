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
"""

from __future__ import annotations

import argparse
import importlib
import subprocess
import sys
import time
from typing import TYPE_CHECKING, Protocol

from monitor_layout import choose, fallback, parse_xrandr, plan
from monitor_verify import verify

if TYPE_CHECKING:
    from collections.abc import Callable

    from monitor_layout import Output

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


def apply_once(
    primary: str | None,
    run: Callable[[list[str]], str] = _run,
    settle: Callable[[], None] = _settle,
    tries: int = MODE_TRIES,
    caps: dict[str, float] | None = None,
    check: Callable[[str, str, str], bool] | None = None,
) -> bool:
    """Apply the best layout; return whether xrandr had to change anything.

    Every output switched to a rate above its safe floor is verified
    (``monitor_verify``); one that fails gets capped at the next slower rate
    in ``caps`` and the layout is re-applied, until all pass or sit at the
    floor. ``caps`` is mutated so later hotplugs remember the step-down.
    ``check`` defaults to ``monitor_verify.verify``, looked up per call.
    """
    caps = {} if caps is None else caps
    check = check or verify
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
            if check(output.name, geometry, f"{mode.rate} Hz"):
                _log(f"verified: {output.name} {mode.size}@{mode.rate}")
                continue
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
) -> None:
    """Apply, but log a failed xrandr instead of dying.

    One bad monitor must not stop every later hotplug from being handled.
    """
    try:
        apply_once(primary, run, settle, caps=caps)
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
) -> None:
    """Apply now, then once per burst of RandR output events, forever."""
    # One dict for the watcher's life: a step-down sticks across hotplugs.
    caps = {} if caps is None else caps
    display = display or _open_display()
    # Without announcing RandR >= 1.2 the server never sends output events.
    display.xrandr_query_version()
    display.screen().root.xrandr_select_input(OUTPUT_CHANGE_MASK)
    _safe_apply(primary, run, settle, caps)
    while True:
        display.next_event()
        settle()
        # Our own xrandr call and multi-output plugs emit several events;
        # drain them so one burst costs one re-plan.
        while display.pending_events():
            display.next_event()
        _safe_apply(primary, run, settle, caps)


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
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--once", action="store_true", help="apply and exit")
    mode.add_argument("--dry-run", action="store_true", help="print, change nothing")
    args = parser.parse_args(argv)
    caps = dict(args.max_rate)
    if args.dry_run:
        planned = plan(_query(run, _settle, MODE_TRIES), args.primary, caps)
        sys.stdout.write(" ".join(["xrandr", *planned]) + "\n")
    elif args.once:
        apply_once(args.primary, run, caps=caps)
    else:
        watch(args.primary, caps=caps)
    return 0


if __name__ == "__main__":
    sys.exit(main())
