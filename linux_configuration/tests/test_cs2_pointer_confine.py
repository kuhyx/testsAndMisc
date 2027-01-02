"""Tests for gaming/cs2_pointer_confine.py: when the pointer is held, and where."""

from __future__ import annotations

from pathlib import Path
import sys
from typing import Any

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "gaming"))

import cs2_pointer_confine as confine


def _con(**changes: Any) -> dict[str, Any]:
    """Return a focused, fullscreen CS2 container with ``changes`` applied."""
    return {
        "focused": True,
        "fullscreen_mode": 1,
        "window_properties": {"class": "cs2"},
        "rect": {"x": 0, "y": 0, "width": 3840, "height": 2160},
        **changes,
    }


def test_fullscreen_cs2_holds_its_monitor() -> None:
    """The box is the window's own rectangle."""
    assert confine.cs2_rect(_con()) == (0, 0, 3840, 2160)


@pytest.mark.parametrize(
    "changes",
    [
        {"window_properties": {"class": "Terminator"}},
        {"window_properties": None},
        {"fullscreen_mode": 0},
        {"rect": {"x": 0, "y": 0, "width": 0, "height": 0}},
    ],
)
def test_anything_else_lets_go(changes: dict[str, Any]) -> None:
    """Another window, no window, not fullscreen, or not drawn yet."""
    assert confine.cs2_rect(_con(**changes)) is None


def test_focused_finds_the_nested_window() -> None:
    """The tree is searched through tiled and floating children."""
    cs2 = _con()
    tree = {"nodes": [{"nodes": [_con(focused=False)], "floating_nodes": [cs2]}]}
    assert confine.focused(tree) is cs2


def test_no_focus_lets_go() -> None:
    """A tree without a focused container holds nothing."""
    assert confine.cs2_rect(confine.focused({"nodes": []})) is None
