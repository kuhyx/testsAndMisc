"""Verify the js_anki examples, then write the cards as JSON and as ``.apkg``.

Usage: ``python -m python_pkg.js_anki_site.build_data OUT_DIR``
(needs ``genanki`` installed and ``node`` on PATH).
"""

from __future__ import annotations

import json
from pathlib import Path
import sys

from python_pkg.js_anki.deck import build_package, cards_for
from python_pkg.js_anki.models import load_all
from python_pkg.js_anki.verify import verify


def records() -> list[dict[str, str]]:
    """Return every card of the deck as a JSON-ready record."""
    return [
        {
            "id": f"{entry.uid}:{kind}",
            "family": entry.family,
            "tier": entry.tier,
            "kind": kind,
            "front": front,
            "back": back,
            "example": entry.example if kind == "task" else "",
            "expected": entry.expected if kind == "task" else "",
        }
        for entry in load_all()
        for kind, front, back in cards_for(entry)
    ]


def build(out: Path) -> int:
    """Write ``cards.json`` and ``js_cards.apkg``; return the card count."""
    entries = load_all()
    verify(entries)
    out.mkdir(parents=True, exist_ok=True)
    package, count = build_package(entries)
    package.write_to_file(str(out / "js_cards.apkg"))
    (out / "cards.json").write_text(
        json.dumps(records(), ensure_ascii=False), encoding="utf-8"
    )
    return count


if __name__ == "__main__":
    build(Path(sys.argv[1]))
