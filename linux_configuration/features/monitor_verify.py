#!/usr/bin/env python3
"""Check that a monitor really shows a just-set mode, like a game's "keep?".

``monitor_autoconfig`` calls :func:`verify` after switching an output to a
rate above its safe floor; ``False`` makes it step down a rate.

- DisplayPort: silent. The sink's DPCD link status, read over the AUX
  channel (``/dev/drm_dp_aux*``, readable by group ``i2c`` through the udev
  rule ``setup_monitor_autoconfig.sh`` installs), says whether every lane is
  locked and the receiver is in sync: the monitor's own "I have a picture".
- Anything else (HDMI on nouveau exposes no DDC/SCDC bus to read): a dialog
  on that output only asks for one of four shuffled numbers. A timeout or a
  wrong button means not visible, so a black screen can never pass.

Added 2026-12-19: the G27Q on HDMI-1 went black at 1440p@143.98 once.
"""

from __future__ import annotations

import contextlib
from dataclasses import dataclass, field
import os
from pathlib import Path
import random
import re
import subprocess
import time
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from collections.abc import Callable

AUX_CLASS = Path("/sys/class/drm_dp_aux_dev")
# DPCD addresses (DisplayPort 1.2, section 2.9.3).
LANE_COUNT_SET = 0x101
LANE_STATUS = 0x202  # 0x202..0x205: lanes 0-1, lanes 2-3, align, sink
LANE_OK = 0x7  # CR_DONE | CHANNEL_EQ_DONE | SYMBOL_LOCKED
# Link training takes a moment after a mode set; poll this long.
DP_TRIES = 6
DP_WAIT = 0.5
CHALLENGE_SECONDS = 15
MAX_LANES = 4
STATUS_BYTES = 4
_TITLE = "Monitor check"
_GEOMETRY = re.compile(r"^(?P<w>\d+)x(?P<h>\d+)\+(?P<x>\d+)\+(?P<y>\d+)$")


def aux_for(output: str, aux_class: Path = AUX_CLASS) -> Path | None:
    """The ``/dev/drm_dp_aux*`` node whose AUX channel is named ``output``."""
    if not aux_class.is_dir():
        return None
    for node in sorted(aux_class.iterdir()):
        with contextlib.suppress(OSError):
            if (node / "name").read_text().strip() == output:
                return Path("/dev") / node.name
    return None


def read_dpcd(aux: Path, offset: int, count: int) -> bytes:
    """Read ``count`` DPCD bytes at ``offset`` from an AUX device node."""
    fd = os.open(aux, os.O_RDONLY)
    try:
        return os.pread(fd, count, offset)
    finally:
        os.close(fd)


def link_locked(lane_count: int, status: bytes) -> bool:
    """DPCD 0x202..0x205 say every active lane locked and the sink in sync."""
    if not 0 < lane_count <= MAX_LANES or len(status) < STATUS_BYTES:
        return False
    lanes = [status[0] & 0xF, status[0] >> 4, status[1] & 0xF, status[1] >> 4]
    aligned = lane_count == 1 or bool(status[2] & 0x1)
    in_sync = bool(status[3] & 0x1)
    return all(lane & LANE_OK == LANE_OK for lane in lanes[:lane_count]) and (
        aligned and in_sync
    )


def dp_link_ok(
    aux: Path,
    read: Callable[[Path, int, int], bytes] = read_dpcd,
    sleep: Callable[[float], None] = time.sleep,
) -> bool | None:
    """Poll the DP link until locked; ``None`` if the AUX node never answers.

    nouveau's AUX channel drops the odd transfer ("invalid native reply"),
    so a read error is retried like an unlocked link; only an AUX node that
    fails every try (no permission, unplugged) defers to the dialog.
    """
    answered = False
    for attempt in range(DP_TRIES):
        try:
            lanes = read(aux, LANE_COUNT_SET, 1)[0] & 0x1F
            status = read(aux, LANE_STATUS, STATUS_BYTES)
        except OSError, IndexError:
            pass
        else:
            answered = True
            if link_locked(lanes, status):
                return True
        if attempt < DP_TRIES - 1:
            sleep(DP_WAIT)
    return False if answered else None


def _run(argv: list[str]) -> str:
    """Run a command, return stdout; raise on non-zero exit."""
    return subprocess.run(argv, check=True, capture_output=True, text=True).stdout


def _window_of(
    title: str, run: Callable[[list[str]], str], sleep: Callable[[float], None]
) -> str:
    """X window id of the dialog titled ``title``; ``""`` if it never maps."""
    for _ in range(30):
        with contextlib.suppress(subprocess.CalledProcessError):
            found = run(["xdotool", "search", "--onlyvisible", "--name", f"^{title}$"])
            if found.split():
                return found.split()[0]
        sleep(0.1)
    return ""


def _pin(wid: str, geometry: str, run: Callable[[list[str]], str]) -> None:
    """Float the dialog and centre it on the output at ``geometry``."""
    match = _GEOMETRY.match(geometry)
    shell = run(["xdotool", "getwindowgeometry", "--shell", wid])
    size = dict(line.split("=", 1) for line in shell.split() if "=" in line)
    if not match or "WIDTH" not in size or "HEIGHT" not in size:
        return
    x = int(match["x"]) + (int(match["w"]) - int(size["WIDTH"])) // 2
    y = int(match["y"]) + (int(match["h"]) - int(size["HEIGHT"])) // 2
    move = f"[id={wid}] floating enable, move absolute position {x} px {y} px"
    run(["i3-msg", "-q", move])


def _popen(argv: list[str]) -> subprocess.Popen[str]:
    """Start the dialog (looked up per call so tests can stub it)."""
    return subprocess.Popen(argv, text=True)


def _sleep(seconds: float) -> None:
    time.sleep(seconds)


@dataclass(frozen=True)
class DialogIo:
    """The side effects ``challenge`` needs, swappable in tests."""

    run: Callable[[list[str]], str] = _run
    popen: Callable[[list[str]], subprocess.Popen[str]] = _popen
    sleep: Callable[[float], None] = _sleep
    rng: random.Random = field(default_factory=random.SystemRandom)


def challenge(
    output: str, geometry: str, label: str, io: DialogIo | None = None
) -> bool:
    """Ask on ``output`` only for one of four numbers; ``True`` iff clicked."""
    io = io or DialogIo()
    run, popen, sleep, rng = io.run, io.popen, io.sleep, io.rng
    numbers = rng.sample(range(1, 10), 4)
    target = rng.choice(numbers)
    title = f"{_TITLE} {output} #{rng.randrange(10**9)}"
    text = (
        f"<span size='x-large'>{output} now at <b>{label}</b>\n\n"
        f"Click <b>{target}</b> within {CHALLENGE_SECONDS}s to keep it.\n"
        "No click: a slower rate is tried.</span>"
    )
    with contextlib.suppress(subprocess.CalledProcessError, OSError):
        run(["i3-msg", "-q", f"focus output {output}"])
    buttons = [f"--button=  {n}  :{n}" for n in numbers]
    try:
        dialog = popen(
            ["yad", f"--title={title}", "--text-align=center", "--borders=20",
             "--fixed", "--on-top", f"--timeout={CHALLENGE_SECONDS}",
             f"--text={text}", *buttons],
        )  # fmt: skip
    except OSError:
        return False
    wid = _window_of(title, run, sleep)
    if wid:
        with contextlib.suppress(subprocess.CalledProcessError, OSError):
            _pin(wid, geometry, run)
    return dialog.wait() == target


def verify(
    output: str,
    geometry: str,
    label: str,
    aux: Callable[[str], Path | None] = aux_for,
    dp_check: Callable[[Path], bool | None] = dp_link_ok,
    ask: Callable[[str, str, str], bool] = challenge,
) -> bool:
    """Does ``output`` show its new mode? DP link status first, else ask kuhy."""
    node = aux(output)
    if node is not None:
        locked = dp_check(node)
        if locked is not None:
            return locked
    return ask(output, geometry, label)
