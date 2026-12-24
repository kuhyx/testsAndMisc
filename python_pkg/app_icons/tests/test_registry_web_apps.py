"""Tests for the apps made from a browser build (see ``_apps_web``)."""

from __future__ import annotations

import dataclasses
from pathlib import Path

import numpy as np
from PIL import Image
import pytest

from python_pkg.app_icons import _apps_web, fit, generate, glyphs, labels, render, style

_WEB = {app.key: app for app in _apps_web.WEB_APPS}


def _smallest_gap(glyph_name: str, tmp_path: Path) -> int:
    """Return the narrowest gap between two inks on the centre lines, in px."""
    glyph = glyphs.get_glyph(glyph_name)
    svg = render.build_svg(
        glyph,
        "#FFFFFF",
        with_background=False,
        offset=fit.placement(glyph, "#FFFFFF"),
    )
    png = tmp_path / f"{glyph_name}.png"
    render.rasterise(svg, png, style.CANVAS)
    with Image.open(png) as image:
        ink = np.asarray(image.convert("RGBA"))[..., 3] > 127
    centre = int(style.CENTRE)
    gaps = [style.CANVAS]
    for line in (ink[centre, :], ink[:, centre]):
        edges = np.flatnonzero(np.diff(line.astype(np.int8)))
        gaps += [int(b - a) for a, b in zip(edges[1::2], edges[2::2], strict=False)]
    return min(gaps)


def test_thirteen_apps_each_with_its_own_glyph_and_folder() -> None:
    assert len(_WEB) == 13
    assert len({app.glyph for app in _WEB.values()}) == 13
    assert len({app.asset_dir for app in _WEB.values()}) == 13


@pytest.mark.parametrize("key", sorted(_WEB))
class TestWebAppEntries:
    def test_label_fits_the_launcher(self, key: str) -> None:
        assert labels.label_problems(_WEB[key].label) == []

    def test_renders_standard_size_set(self, key: str, tmp_path: Path) -> None:
        app = dataclasses.replace(_WEB[key], repo=tmp_path / key)
        assert len(generate.write_assets(app)) == 6

    def test_gaps_stay_open_at_final_scale(self, key: str, tmp_path: Path) -> None:
        assert _smallest_gap(_WEB[key].glyph, tmp_path) >= style.MIN_NEGATIVE_SPACE
