"""Later registry entries, split out of :mod:`apps` for the 250-line cap.

Which file an entry lives in carries no meaning; :data:`apps.APPS` merges both.
"""

from __future__ import annotations

from pathlib import Path
from typing import Final

from python_pkg.app_icons._app_icon import AppIcon

_HOME = Path.home()

MORE_APPS: Final[tuple[AppIcon, ...]] = (
    AppIcon(
        key="tutor",
        repo=_HOME / "src/tutor/app",
        accent="#B8862E",
        glyph="lightbulb",
        icon_name="tutor",
        # Desktop is the web build in a Chrome --app window, as for todo
        # and home_inventory, whose desktop entries use the hicolor set.
        linux=True,
    ),
    AppIcon(
        key="tunedeck",
        repo=_HOME / "src/tunedeck",
        accent="#B8862E",
        glyph="headphones",
        icon_name="tunedeck",
        # Desktop is a web build behind a local wrapper in a Chrome --app
        # window (see the repo's SPEC.md), so it gets the hicolor set too.
        linux=True,
    ),
    AppIcon(
        key="sufler",
        repo=_HOME / "src/sufler",
        accent="#B8862E",
        glyph="prompt-bubble",
        icon_name="sufler",
        # packaging/sufler.desktop (Icon=sufler) installs the hicolor set
        # from packaging/icons via the PKGBUILD.
        linux=True,
    ),
    AppIcon(
        key="plainfix",
        repo=_HOME / "src/plainfix",
        accent="#B8862E",
        glyph="screwdriver",
        icon_name="plainfix",
        # The PC side is a host with no window (bin/plainfix_host.dart).
        linux=False,
    ),
    AppIcon(
        key="macro_cam",
        repo=_HOME / "src/macro-cam",
        accent="#B8862E",
        glyph="camera",
        icon_name="macro-cam",
        # Android only: no linux/ target and no desktop entry.
        linux=False,
    ),
    AppIcon(
        key="kartka",
        repo=_HOME / "src/kartka",
        accent="#B8862E",
        glyph="document-split",
        icon_name="kartka",
        # desktop/install_desktop_entry.sh installs desktop/icons/<size>/
        # kartka.png into hicolor; its header names `--linux-out desktop/icons`.
        linux=True,
    ),
    AppIcon(
        key="leetcode",
        repo=_HOME / "src/leetcode-guard/app",
        accent="#B8862E",
        glyph="code-brackets",
        icon_name="leetcode-guard-app",
        # tool/install_desktop.sh writes leetcode-guard-app.desktop. It points
        # Icon= at assets/icon/icon.png today, not at a hicolor set.
        linux=True,
    ),
    AppIcon(
        key="todoimpl",
        repo=_HOME / "src/todoImplementer/app",
        accent="#B8862E",
        glyph="screen-tick-play",
        icon_name="todoimpl",
        # Android only: no linux/ target and no desktop entry. The desktop
        # board is the separate web/ TypeScript app, not this Flutter build.
        linux=False,
    ),
    AppIcon(
        key="logo_review",
        repo=_HOME / "src/logo-review/app",
        accent="#B8862E",
        glyph="square-tick",
        icon_name="logo-review",
        # Android only: the desktop half is the server's own web page.
        linux=False,
    ),
    AppIcon(
        key="mahjong",
        repo=_HOME / "src/mahjong-teacher/app",
        accent="#B8862E",
        glyph="mahjong-tile",
        icon_name="mahjong",
        # Android only: the PC plays the same game in a normal browser.
        linux=False,
    ),
    AppIcon(
        key="game_research",
        repo=_HOME / "src/game-research",
        accent="#B8862E",
        glyph="gamepad-rec",
        icon_name="game-research",
        # Flutter web in a Chrome --app window, no Android build: hicolor set.
        linux=True,
    ),
    AppIcon(
        key="remont",
        repo=_HOME / "src/remont",
        accent="#B8862E",
        glyph="paint-roller",
        icon_name="remont",
        # Android only: the survey phone app.
        linux=False,
    ),
    AppIcon(
        key="app_store",
        repo=_HOME / "src/app-store/app",
        accent="#B8862E",
        glyph="bag-down",
        icon_name="app-store",
        # Android only: the shelf itself is a Python CLI.
        linux=False,
    ),
    AppIcon(
        key="cs2_coach",
        repo=_HOME / "src/cs2-coach/app",
        accent="#B8862E",
        glyph="crosshair",
        icon_name="cs2-coach",
        # Android only: the PC coach is Python.
        linux=False,
    ),
    AppIcon(
        key="pacman",
        repo=_HOME / "src/pacman-yay-gui/app",
        accent="#B8862E",
        glyph="pellet-eater",
        icon_name="pacman-yay-gui",
        # Flutter web in a Chrome --app window, no Android build: hicolor set.
        linux=True,
    ),
    AppIcon(
        key="ksiegowosc",
        repo=_HOME / "src/ksiegowosc/apps/app",
        accent="#B8862E",
        glyph="calculator",
        icon_name="ksiegowosc",
        # Android only: the books run as TypeScript tools.
        linux=False,
    ),
    AppIcon(
        key="margin_call",
        repo=_HOME / "src/margin-call/app",
        accent="#B8862E",
        glyph="candles-down",
        icon_name="margin-call",
        # Android first (the Flutter port of the TypeScript engine).
        linux=False,
    ),
    AppIcon(
        key="personal_finance",
        repo=_HOME / "src/personal-finance",
        accent="#B8862E",
        glyph="wallet",
        icon_name="personal-finance",
        # Android first; `flutter run -d linux` is only the dev loop.
        linux=False,
    ),
    AppIcon(
        key="messenger_check",
        repo=_HOME / "src/messenger-check",
        accent="#B8862E",
        glyph="bubble-tick",
        icon_name="messenger-check",
        # Android only: it reads the phone's own hosts file and resolver.
        linux=False,
    ),
    AppIcon(
        key="mail_client",
        repo=_HOME / "src/mail-client",
        accent="#B8862E",
        glyph="envelope",
        icon_name="mail-client",
        # The same Flutter build runs on Android and the Linux desktop.
        linux=True,
    ),
    AppIcon(
        key="foss_audit",
        repo=_HOME / "src/foss-audit/app",
        accent="#B8862E",
        glyph="lens-keyhole",
        icon_name="foss-audit",
        # Android only: on the PC foss-audit is the Astro UI.
        linux=False,
    ),
    AppIcon(
        key="google_calendar_client",
        repo=_HOME / "src/google-calendar-client",
        accent="#B8862E",
        glyph="calendar-day",
        icon_name="google-calendar-client",
        # The same Flutter build runs on Android and the Linux desktop.
        linux=True,
    ),
    AppIcon(
        key="pc_status",
        repo=_HOME / "src/pc-status/app",
        accent="#B8862E",
        glyph="screen-pulse",
        icon_name="pc-status",
        # Android only: it shows the PC from afar.
        linux=False,
    ),
    AppIcon(
        key="osm_transit_planner",
        repo=_HOME / "src/osm-transit-planner",
        accent="#B8862E",
        glyph="pin-bus",
        icon_name="osm-transit-planner",
        # Android and the browser; no Linux build.
        linux=False,
    ),
    AppIcon(
        key="foss_messenger_client",
        repo=_HOME / "src/foss-messenger-client",
        accent="#B8862E",
        glyph="bubble-dots",
        icon_name="foss-messenger-client",
        # The Linux desktop is the only build so far.
        linux=True,
    ),
)
