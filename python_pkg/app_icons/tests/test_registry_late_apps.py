"""Tests for the apps iconed since 2026-12-18 (see ``_glyph_art_late``).

Each glyph renders through the real pipeline into ``tmp_path`` (never the
app's own repo), and its gaps are measured at the final fitted scale, where
they shrink with the glyph.
"""

from __future__ import annotations

import dataclasses
from typing import TYPE_CHECKING

import numpy as np
from PIL import Image
import pytest

from python_pkg.app_icons import apps, fit, generate, glyphs, labels, render, style

if TYPE_CHECKING:
    from pathlib import Path

# key -> (glyph, icon_name, linux, repo path under ~, label)
_EXPECTED: dict[str, tuple[str, str, bool, str, str]] = {
    "remont": ("paint-roller", "remont", False, "src/remont", "Remont"),
    "app_store": ("bag-down", "app-store", False, "src/app-store/app", "AppStore"),
    "plainfix": ("screwdriver", "plainfix", False, "src/plainfix", "Plainfix"),
    "cs2_coach": ("crosshair", "cs2-coach", False, "src/cs2-coach/app", "CSCoach"),
    "pacman": (
        "pellet-eater",
        "pacman-yay-gui",
        True,
        "src/pacman-yay-gui/app",
        "Pacman",
    ),
    "ksiegowosc": (
        "calculator",
        "ksiegowosc",
        False,
        "src/ksiegowosc/apps/app",
        "Books",
    ),
    "margin_call": (
        "candles-down",
        "margin-call",
        False,
        "src/margin-call/app",
        "MarginCall",
    ),
    "personal_finance": (
        "wallet",
        "personal-finance",
        False,
        "src/personal-finance",
        "Finanse",
    ),
    "messenger_check": (
        "bubble-tick",
        "messenger-check",
        False,
        "src/messenger-check",
        "MsgCheck",
    ),
    "mail_client": ("envelope", "mail-client", True, "src/mail-client", "Mail"),
    "foss_audit": (
        "lens-keyhole",
        "foss-audit",
        False,
        "src/foss-audit/app",
        "FossAudit",
    ),
    "google_calendar_client": (
        "calendar-day",
        "google-calendar-client",
        True,
        "src/google-calendar-client",
        "Calendar",
    ),
    "pc_status": (
        "screen-pulse",
        "pc-status",
        False,
        "src/pc-status/app",
        "PcStatus",
    ),
    "osm_transit_planner": (
        "pin-bus",
        "osm-transit-planner",
        False,
        "src/osm-transit-planner",
        "Transit",
    ),
    "foss_messenger_client": (
        "bubble-dots",
        "foss-messenger-client",
        True,
        "src/foss-messenger-client",
        "Messenger",
    ),
    "bolero_flavor_keeper": (
        "glass-tick",
        "bolero-flavor-keeper",
        False,
        "src/bolero-flavor-keeper",
        "Bolero",
    ),
    "design_gallery": (
        "gallery-frames",
        "design-gallery",
        False,
        "src/design-gallery/app",
        "Designs",
    ),
    "phd_roadmap_app": (
        "mortarboard",
        "phd-roadmap-app",
        False,
        "src/phd-roadmap-app",
        "PhD",
    ),
    "wsg_grabber": (
        "film-down",
        "wsg-grabber",
        True,
        "src/wsg-grabber",
        "Grabber",
    ),
    "claude_phone": (
        "phone-prompt",
        "claude-phone",
        False,
        "src/claude-phone",
        "Claude",
    ),
    "activity_tracker": (
        "pulse-line",
        "activity-tracker",
        True,
        "src/personal-activity-tracker/app",
        "Activity",
    ),
    "universal_todo": (
        "tray-tick",
        "universal-todo",
        False,
        "src/universal-todo-lock/app",
        "Tasks",
    ),
    "watch_app": (
        "play-progress",
        "mpv-watch-tracker",
        False,
        "src/mpv-watch-tracker/app",
        "Watched",
    ),
}


def _row_gaps(
    glyph_name: str, tmp_path: Path, axis: int, at: int = int(style.CENTRE)
) -> list[int]:
    """Transparent runs between ink runs through one line of the canvas."""
    glyph = glyphs.get_glyph(glyph_name)
    placement = fit.placement(glyph, "#FFFFFF")
    png = tmp_path / f"{glyph_name}.png"
    svg = render.build_svg(glyph, "#FFFFFF", with_background=False, offset=placement)
    render.rasterise(svg, png, style.CANVAS)
    with Image.open(png) as image:
        alpha = np.asarray(image.convert("RGBA"))[..., 3]
    line = alpha[:, at] if axis == 0 else alpha[at, :]
    ink = np.flatnonzero(np.diff((line > 127).astype(np.int8)))
    return [int(b - a) for a, b in zip(ink[1::2], ink[2::2], strict=False)]


@pytest.mark.parametrize("key", sorted(_EXPECTED))
class TestLateAppEntries:
    def test_entry_matches_disk_facts(self, key: str) -> None:
        glyph, icon_name, linux, repo, label = _EXPECTED[key]
        app = apps.get_app(key)
        assert (app.glyph, app.icon_name, app.linux) == (glyph, icon_name, linux)
        assert app.repo == apps.Path.home() / repo
        assert app.label == label
        assert labels.label_problems(label) == []

    def test_renders_standard_size_set(self, key: str, tmp_path: Path) -> None:
        app = dataclasses.replace(apps.get_app(key), repo=tmp_path / key)
        written = generate.write_assets(app)
        assert len(written) == 6
        for path in written:
            if path.suffix == ".png":
                with Image.open(path) as image:
                    assert image.size == (style.CANVAS, style.CANVAS)


@pytest.mark.parametrize(
    ("glyph", "axis", "count"),
    [
        ("crosshair", 0, 2),  # tick+ring, dot, ring+tick (ticks pierce the ring)
        ("crosshair", 1, 2),
        ("pellet-eater", 1, 2),  # mouth to near pellet, pellet to pellet
        ("calculator", 0, 5),  # wall, display, three keys, wall
        ("calculator", 1, 4),  # wall, three keys, wall
        ("bag-down", 0, 3),  # handle, top edge, arrow, bottom edge
        ("paint-roller", 0, 1),
        ("wallet", 0, 2),  # card top to body top, body top to bottom
        ("wallet", 1, 1),  # left wall to the clasp
        ("bubble-tick", 0, 2),  # top wall to the tick, tick to bottom wall
        ("bubble-tick", 1, 2),  # left wall to the tick, tick to right wall
        ("bubble-dots", 0, 2),  # top wall to the dot, dot to bottom wall
        ("bubble-dots", 1, 4),  # left wall, three dots, right wall
        ("glass-tick", 0, 2),  # rim to the tick, tick to the base
        ("glass-tick", 1, 2),  # left wall to the tick, tick to right wall
        ("tray-tick", 0, 1),  # tick to the tray floor
        ("play-progress", 0, 1),  # triangle to the bar
        ("envelope", 0, 2),  # top wall to the flap, flap to bottom wall
        ("lens-keyhole", 0, 2),  # rim to the keyhole, keyhole to rim
        ("lens-keyhole", 1, 2),
        ("calendar-day", 0, 2),  # top edge to the month line, line to bottom edge
        ("screen-pulse", 0, 3),  # top wall, pulse, bottom wall, stand bar
        ("pin-bus", 0, 2),  # roof to windscreen, windscreen to bumper
        ("pin-bus", 1, 3),  # bus side, headlight, headlight, bus side
        ("mortarboard", 0, 1),  # board to the cap below it
        ("candles-down", 1, 2),  # body to body, twice  # roller cover to the arm
    ],
)
def test_negative_space_at_final_scale(
    glyph: str, axis: int, count: int, tmp_path: Path
) -> None:
    gaps = _row_gaps(glyph, tmp_path, axis)
    assert len(gaps) == count
    assert min(gaps) >= style.MIN_NEGATIVE_SPACE


@pytest.mark.parametrize(("axis", "at"), [(0, 680), (1, 340)])
def test_gallery_frames_stay_apart(axis: int, at: int, tmp_path: Path) -> None:
    """Its centre lines run through the gaps, so it is measured off-centre."""
    gaps = _row_gaps("gallery-frames", tmp_path, axis, at)
    assert len(gaps) == 1
    assert gaps[0] >= style.MIN_NEGATIVE_SPACE


def test_mortarboard_tassel_hangs_clear_of_the_cap(tmp_path: Path) -> None:
    """Below the board, a row crosses only the cap and the tassel."""
    gaps = _row_gaps("mortarboard", tmp_path, 1, 650)
    assert len(gaps) == 1
    assert gaps[0] >= style.MIN_NEGATIVE_SPACE


@pytest.mark.parametrize(("at", "count"), [(380, 3), (512, 3), (680, 2)])
def test_film_down_holes_stay_open(at: int, count: int, tmp_path: Path) -> None:
    """A row crosses both perforations, and the arrow until its tip."""
    gaps = _row_gaps("film-down", tmp_path, 1, at)
    assert len(gaps) == count
    assert min(gaps) >= style.MIN_NEGATIVE_SPACE


@pytest.mark.parametrize(("at", "count"), [(465, 2), (647, 2)])
def test_phone_prompt_stays_off_the_walls(at: int, count: int, tmp_path: Path) -> None:
    """The chevron's row and the bar's row each keep air on both sides."""
    gaps = _row_gaps("phone-prompt", tmp_path, 1, at)
    assert len(gaps) == count
    assert min(gaps) >= style.MIN_NEGATIVE_SPACE


def test_phone_prompt_chevron_stays_off_the_bar(tmp_path: Path) -> None:
    """Straight down through both: body, chevron, bar, body."""
    gaps = _row_gaps("phone-prompt", tmp_path, 0)
    assert len(gaps) == 3
    assert min(gaps) >= style.MIN_NEGATIVE_SPACE
