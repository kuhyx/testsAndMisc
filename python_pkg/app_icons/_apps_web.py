"""Apps whose phone version is their browser build (2026-12-24).

utils ``site_app/android.py`` packs that build into an APK and reads the icon
from the repo; the factory and the siege are Godot games, exported by Godot itself.
issue-dashboard is a Flutter app around the page that the PC serves, and
pielgrzymka is a Flutter app for the phone alone. None has a
Linux desktop build that takes icons from here.
"""

from __future__ import annotations

from pathlib import Path
from typing import Final

from python_pkg.app_icons._app_icon import AppIcon

_SRC = Path.home() / "src"

# (key, repo under ~/src, glyph). The icon name is the key with dashes.
_ROWS: Final[tuple[tuple[str, str, str], ...]] = (
    ("artgate_gen", "artgate-gen", "picture-peaks"),
    ("awesome_mcp_explorer", "awesome-mcp-explorer", "compass"),
    ("cc_token_lens", "cc-token-lens", "lens-bars"),
    ("draft_studio", "draft-studio", "pencil-line"),
    ("gpu_mvs", "gpu-mvs", "cube"),
    ("mangatl", "mangatl", "manga-panels"),
    ("system_maintenance", "system-maintenance", "spanner"),
    # Three apps in one repo, so each keeps its icon beside its page.
    ("sql_drills", "testsAndMisc/python_pkg/sql_drills_site", "database"),
    ("js_cards", "testsAndMisc/python_pkg/js_anki_site", "cards-bolt"),
    ("random_jpg", "testsAndMisc/python_pkg/random_jpg_site", "die-five"),
    ("parody_factory_builder", "parody-factory-builder", "factory"),
    ("fifteen_dollar_siege", "fifteen-dollar-siege", "castle-gate"),
    ("d30_artillery_sim", "d30-artillery-sim", "howitzer"),
    ("issue_dashboard", "issue-dashboard/app", "board-columns"),
    ("pielgrzymka", "pielgrzymka", "mitre"),
)

WEB_APPS: Final[tuple[AppIcon, ...]] = tuple(
    AppIcon(
        key=key,
        repo=_SRC / repo,
        accent="#B8862E",
        glyph=glyph,
        icon_name=key.replace("_", "-"),
        linux=False,
        icon_folder="" if repo.startswith("testsAndMisc/") else "assets/icon",
    )
    for key, repo, glyph in _ROWS
)
