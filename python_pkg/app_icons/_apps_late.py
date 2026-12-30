"""The newest registry entries, split out of :mod:`apps` for the 250-line cap.

Which file an entry lives in carries no meaning; :data:`apps.APPS` merges all.
"""

from __future__ import annotations

from pathlib import Path
from typing import Final

from python_pkg.app_icons._app_icon import AppIcon

_HOME = Path.home()

LATE_APPS: Final[tuple[AppIcon, ...]] = (
    AppIcon(
        key="bolero_flavor_keeper",
        repo=_HOME / "src/bolero-flavor-keeper",
        accent="#B8862E",
        glyph="glass-tick",
        icon_name="bolero-flavor-keeper",
        # Android only.
        linux=False,
    ),
    AppIcon(
        key="design_gallery",
        repo=_HOME / "src/design-gallery/app",
        accent="#B8862E",
        glyph="gallery-frames",
        icon_name="design-gallery",
        # Android only.
        linux=False,
    ),
    AppIcon(
        key="phd_roadmap_app",
        repo=_HOME / "src/phd-roadmap-app",
        accent="#B8862E",
        glyph="mortarboard",
        icon_name="phd-roadmap-app",
        # Android and web only.
        linux=False,
    ),
    AppIcon(
        key="wsg_grabber",
        repo=_HOME / "src/wsg-grabber",
        accent="#B8862E",
        glyph="film-down",
        icon_name="wsg-grabber",
        linux=True,
    ),
    AppIcon(
        key="claude_phone",
        repo=_HOME / "src/claude-phone",
        accent="#B8862E",
        glyph="phone-prompt",
        icon_name="claude-phone",
        # Android only, and no Flutter: `generate` without `--android`; the app
        # keeps the glyph as a vector in its own res/drawable.
        linux=False,
    ),
    AppIcon(
        key="universal_todo",
        repo=_HOME / "src/universal-todo-lock/app",
        accent="#B8862E",
        glyph="tray-tick",
        icon_name="universal-todo",
        # Android only.
        linux=False,
    ),
    AppIcon(
        key="activity_tracker",
        repo=_HOME / "src/personal-activity-tracker/app",
        accent="#B8862E",
        glyph="pulse-line",
        icon_name="activity-tracker",
        linux=True,
    ),
    AppIcon(
        key="watch_app",
        repo=_HOME / "src/mpv-watch-tracker/app",
        accent="#B8862E",
        glyph="play-progress",
        icon_name="mpv-watch-tracker",
        # The PC shows the web build; its deploy installs the SVG by itself.
        linux=False,
    ),
)
