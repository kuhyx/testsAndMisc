#!/usr/bin/env python3
"""Keep the mouse on CS2's monitor while CS2 is fullscreen and focused.

CS2 does not hold the pointer itself: on 2027-01-02 fast flicks took it onto
the other monitor, i3 (focus follows mouse) focused the terminal there, and the
pointer jumped between the two windows mid-duel.

XFixes pointer barriers box the monitor in, as ``dwm/pointer-confine.c`` does
for dwm. They stop only the crossing: the game's input is untouched, and a
keyboard focus change (``$mod+Right``) lifts them at once. The X server drops
them if this process dies. i3's events drive it, so it sleeps in between.

Runs as the ``cs2-pointer-confine`` user service
(``install_cs2_pointer_confine.sh``).
"""

from __future__ import annotations

import ctypes
import json
import logging
import re
import subprocess
import sys
from typing import Any, Final

# The same windows as i3/config's "CS2 (cs2-coach)" rules.
CS2_CLASS: Final = re.compile(r"^(cs2|steam_app_730)$")
I3_MSG: Final = "/usr/bin/i3-msg"
CHANGES: Final = frozenset({"focus", "fullscreen_mode", "close", "move"})

Rect = tuple[int, int, int, int]
_logger: Final = logging.getLogger(__name__)


def cs2_rect(con: dict[str, Any]) -> Rect | None:
    """Return the x, y, width, height to hold the pointer in, if ``con`` is CS2."""
    props = con.get("window_properties") or {}
    if not CS2_CLASS.match(props.get("class") or "") or not con.get("fullscreen_mode"):
        return None
    rect = con["rect"]
    if not rect["width"] or not rect["height"]:
        return None  # not drawn yet; X refuses a barrier without length
    return rect["x"], rect["y"], rect["width"], rect["height"]


def focused(node: dict[str, Any]) -> dict[str, Any]:
    """Return the focused container of an i3 tree, ``{}`` if there is none."""
    if node.get("focused"):
        return node
    for child in [*node.get("nodes", []), *node.get("floating_nodes", [])]:
        if found := focused(child):
            return found
    return {}


class Barriers:
    """The four pointer barriers around one monitor."""

    def __init__(self) -> None:
        """Connect to X."""
        self._x11 = ctypes.CDLL("libX11.so.6")
        self._xfixes = ctypes.CDLL("libXfixes.so.3")
        self._x11.XOpenDisplay.restype = ctypes.c_void_p
        self._x11.XDefaultRootWindow.restype = ctypes.c_ulong
        self._xfixes.XFixesCreatePointerBarrier.restype = ctypes.c_ulong
        display = self._x11.XOpenDisplay(None)
        if not display:
            msg = "cannot open the X display"
            raise SystemExit(msg)
        self._display = ctypes.c_void_p(display)
        self._root = ctypes.c_ulong(self._x11.XDefaultRootWindow(self._display))
        event, error = ctypes.c_int(), ctypes.c_int()
        # Xlib needs the extension set up before the first barrier.
        if not self._xfixes.XFixesQueryExtension(
            self._display, ctypes.byref(event), ctypes.byref(error)
        ):
            msg = "the X server has no XFixes"
            raise SystemExit(msg)
        self._ids: list[int] = []
        self._rect: Rect | None = None

    def hold(self, rect: Rect | None) -> None:
        """Box the pointer in ``rect``; ``None`` lets it go."""
        if rect == self._rect:
            return
        for barrier in self._ids:
            self._xfixes.XFixesDestroyPointerBarrier(
                self._display, ctypes.c_ulong(barrier)
            )
        self._ids = []
        if rect:
            x, y, width, height = rect
            right, bottom = x + width, y + height
            self._ids = [
                self._xfixes.XFixesCreatePointerBarrier(
                    self._display, self._root, *line, 0, 0, None
                )
                for line in (
                    (x, y, x, bottom),
                    (right, y, right, bottom),
                    (x, y, right, y),
                    (x, bottom, right, bottom),
                )
            ]
        # XSync, not XFlush: the barriers stand before the next event is read.
        self._x11.XSync(self._display, 0)
        self._rect = rect
        _logger.info("pointer held in %s", rect) if rect else _logger.info("released")


def _wanted() -> Rect | None:
    """Return where i3 says the pointer belongs now."""
    tree = subprocess.run(
        [I3_MSG, "-t", "get_tree"], capture_output=True, text=True, check=True
    )
    return cs2_rect(focused(json.loads(tree.stdout)))


def main() -> int:
    """Follow i3's focus until i3 goes away; the service then restarts this."""
    logging.basicConfig(level=logging.INFO, format="%(message)s")
    barriers = Barriers()
    with subprocess.Popen(
        [I3_MSG, "-t", "subscribe", "-m", '["window", "workspace"]'],
        stdout=subprocess.PIPE,
        text=True,
    ) as events:
        barriers.hold(_wanted())
        for line in events.stdout or ():
            # An event only says when to look: a window just opened has no size in
            # its own focus event yet. Titles change often and move no focus.
            if json.loads(line).get("change") in CHANGES:
                barriers.hold(_wanted())
    return 1


if __name__ == "__main__":
    sys.exit(main())
