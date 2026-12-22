"""Tests for the card export used by the browser version."""

from __future__ import annotations

import json
from typing import TYPE_CHECKING

from python_pkg.js_anki_site import build_data

if TYPE_CHECKING:
    from pathlib import Path


def test_build_writes_the_same_cards_as_the_deck(tmp_path: Path) -> None:
    count = build_data.build(tmp_path / "out")

    cards = json.loads((tmp_path / "out" / "cards.json").read_text(encoding="utf-8"))
    assert len(cards) == count
    assert len({card["id"] for card in cards}) == count
    assert (tmp_path / "out" / "js_cards.apkg").stat().st_size > 0
    for card in cards:
        assert bool(card["example"]) == (card["kind"] == "task")
