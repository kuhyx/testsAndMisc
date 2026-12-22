"""Write the drills of the pinned ``sql_drills`` package as one JSON file.

Usage: ``python build_data.py OUT.json`` (needs ``sql_drills`` installed).
"""

from __future__ import annotations

import importlib.util
import json
from pathlib import Path
import sys


def fixtures_dir() -> Path:
    """Find the fixtures folder of the installed ``sql_drills`` package."""
    spec = importlib.util.find_spec("sql_drills")
    if spec is None or spec.origin is None:
        msg = "sql_drills is not installed"
        raise RuntimeError(msg)
    return Path(spec.origin).parent / "fixtures"


def read_drill(folder: Path) -> dict[str, object]:
    """Return one fixture folder as a JSON-ready record."""
    meta = json.loads((folder / "meta.json").read_text(encoding="utf-8"))
    task = (folder / "DOCS-task.md").read_text(encoding="utf-8").strip()
    title, _, body = task.partition("\n")
    query = folder / "query.sql"
    return {
        "id": folder.name,
        "kind": meta["kind"],
        "title": title.removeprefix("# "),
        "task": body.strip(),
        "schema": (folder / "schema.sql").read_text(encoding="utf-8"),
        "query": query.read_text(encoding="utf-8") if query.exists() else "",
        "expected": [
            line.split("\t")
            for line in (folder / "expected.txt")
            .read_text(encoding="utf-8")
            .splitlines()
        ],
        "errorCode": meta.get("error_code"),
        "errorMessage": meta.get("error_message"),
    }


def build(fixtures: Path, out: Path) -> int:
    """Write every drill under ``fixtures`` to ``out`` and return the count."""
    drills = [read_drill(d) for d in sorted(fixtures.iterdir()) if d.is_dir()]
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(drills, ensure_ascii=False), encoding="utf-8")
    return len(drills)


if __name__ == "__main__":
    build(fixtures_dir(), Path(sys.argv[1]))
