"""Tests for the drill export used by the browser version."""

from __future__ import annotations

import json
from typing import TYPE_CHECKING
from unittest.mock import patch

import pytest

from python_pkg.sql_drills_site import build_data

if TYPE_CHECKING:
    from pathlib import Path


def _fixture(root: Path, name: str, meta: dict[str, object]) -> None:
    folder = root / name
    folder.mkdir(parents=True)
    (folder / "meta.json").write_text(json.dumps(meta), encoding="utf-8")
    (folder / "DOCS-task.md").write_text("# A title\n\nDo it.\n", encoding="utf-8")
    (folder / "schema.sql").write_text("CREATE TABLE t (a INT);", encoding="utf-8")
    (folder / "expected.txt").write_text("1\tx\n2\ty\n", encoding="utf-8")


def test_build_writes_drills_in_folder_order(tmp_path: Path) -> None:
    fixtures = tmp_path / "fixtures"
    _fixture(fixtures, "t01_b", {"kind": "predict", "error_code": 1054})
    _fixture(fixtures, "01_a", {"kind": "write"})
    (fixtures / "t01_b" / "query.sql").write_text("SELECT a;", encoding="utf-8")
    (fixtures / "notes.txt").write_text("ignored", encoding="utf-8")
    out = tmp_path / "out" / "drills.json"

    assert build_data.build(fixtures, out) == 2

    write, predict = json.loads(out.read_text(encoding="utf-8"))
    assert write["id"] == "01_a"
    assert write["title"] == "A title"
    assert write["task"] == "Do it."
    assert write["expected"] == [["1", "x"], ["2", "y"]]
    assert write["query"] == ""
    assert write["errorCode"] is None
    assert predict["query"] == "SELECT a;"
    assert predict["errorCode"] == 1054


def test_fixtures_dir_is_inside_the_package() -> None:
    assert (build_data.fixtures_dir() / "01_pivot_sum").is_dir()


def test_fixtures_dir_without_the_package() -> None:
    with (
        patch.object(build_data.importlib.util, "find_spec", return_value=None),
        pytest.raises(RuntimeError),
    ):
        build_data.fixtures_dir()
