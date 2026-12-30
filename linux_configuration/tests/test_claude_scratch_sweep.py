"""Tests for linux_configuration/fixes/claude_scratch_sweep.py.

Every test sweeps its own folder with a made-up /proc and real git repos. A
file's change time cannot be set back, so the tests move the clock forward.
"""

from __future__ import annotations

import os
from pathlib import Path
import subprocess
import time

import claude_scratch_sweep as cs
import pytest

IDLE = 7 * cs.DAY
UID = os.getuid()


@pytest.fixture(autouse=True)
def _small_units(monkeypatch: pytest.MonkeyPatch) -> None:
    """Count anything over 5 kB as big, so the tests stay fast."""
    monkeypatch.setattr(cs, "MIN_BYTES", 5000)
    monkeypatch.setattr(cs, "BIG_FILE", 50_000)
    monkeypatch.setenv("GIT_CONFIG_GLOBAL", "/dev/null")


@pytest.fixture(name="root")
def swept_root(tmp_path: Path) -> Path:
    """Return the folder to sweep."""
    path = tmp_path / "scratch"
    path.mkdir()
    return path


@pytest.fixture(name="proc")
def empty_proc(tmp_path: Path) -> Path:
    """Return a /proc without processes."""
    path = tmp_path / "proc"
    (path / "net").mkdir(parents=True)
    return path


def _git(tree: Path, *args: str) -> str:
    done = subprocess.run(
        ["/usr/bin/git", "-C", str(tree), *cs.IDENTITY, *args],
        capture_output=True,
        text=True,
        check=True,
    )
    return done.stdout.strip()


def _folder(path: Path, size: int = 9000) -> Path:
    path.mkdir(parents=True)
    (path / "data").write_bytes(b"x" * size)
    return path


def _repo(path: Path) -> Path:
    """Make a repo with one commit on main."""
    _folder(path)
    _git(path, "init", "-q", "-b", "main")
    _git(path, "add", ".")
    _git(path, "commit", "-qm", "first")
    return path


def _published(path: Path) -> Path:
    """Make a repo whose one commit is on its (network) remote."""
    _repo(path)
    _git(path, "remote", "add", "origin", "https://example.invalid/x.git")
    _git(path, "update-ref", "refs/remotes/origin/main", "HEAD")
    return path


def _sweep(root: Path, proc: Path, *, dry_run: bool = False) -> str:
    now = time.time() + IDLE + 60
    return cs.sweep(root, proc, now, idle=IDLE, dry_run=dry_run)


def _bundles(root: Path) -> list[str]:
    return sorted(one.name for one in (root / cs.SAVED).glob("*/*.bundle"))


def _restore(root: Path, target: Path, base: Path | None = None) -> Path:
    """Fetch everything of the only bundle into a repo at ``target``."""
    (bundle,) = (root / cs.SAVED).glob("*/*.bundle")
    if base:
        _git(target.parent, "clone", "-q", str(base), str(target))
    else:
        target.mkdir()
        _git(target, "init", "-q", "-b", "empty")
    _git(target, "fetch", "-q", str(bundle), "+refs/*:refs/back/*")
    return target


def test_big_idle_units_go_and_small_ones_stay(root: Path, proc: Path) -> None:
    """Folders in a project folder and loose big files go; notes stay."""
    _folder(root / "project" / "build")
    (root / "project" / "notes.md").write_text("", encoding="utf-8")
    (root / "film").write_bytes(b"x" * 9000)
    (root / "link").symlink_to(proc)
    assert _sweep(root, proc).startswith("removed 2 folders and files, 0 MB")
    left = sorted(str(one.relative_to(root)) for one in root.rglob("*"))
    assert left == ["link", "project", "project/notes.md"]


def test_young_and_dry_run_delete_nothing(
    root: Path, proc: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    """A unit changed within the idle time stays; a dry run only prints."""
    old = _folder(root / "project" / "old")
    young = _folder(root / "project" / "young")
    later = time.time() + IDLE
    os.utime(young / "data", (later, later))
    assert _sweep(root, proc, dry_run=True).startswith("would remove 1 ")
    assert "project/old" in capsys.readouterr().out
    assert old.exists()
    _sweep(root, proc)
    assert not old.exists()
    assert young.exists()


def test_keep_file_protects(root: Path, proc: Path) -> None:
    """A .keep file keeps its own folder, at both levels."""
    whole = _folder(root / "whole" / "deep")
    (root / "whole" / cs.KEEP).touch()
    child = _folder(root / "project" / "child")
    (child / cs.KEEP).touch()
    gone = _folder(root / "project" / "gone")
    assert _sweep(root, proc).endswith("kept: 2 .keep")
    assert whole.exists()
    assert child.exists()
    assert not gone.exists()


def test_what_a_process_names_stays(root: Path, proc: Path) -> None:
    """A process that names one folder of a project keeps only that one."""
    used, free = _folder(root / "p" / "used"), _folder(root / "p" / "free")
    one = proc / "4242"
    (one / "fd").mkdir(parents=True)
    (one / "cwd").symlink_to(used)
    assert _sweep(root, proc).endswith("kept: 1 in use")
    assert used.exists()
    assert not free.exists()


def test_foreign_files_stay(root: Path) -> None:
    """Another user's files and another filesystem keep a unit."""
    path = _folder(root / "x")
    dev = root.stat().st_dev
    assert cs.look(path, dev, UID + 1).keep == "another user's"
    assert cs.look(path, dev + 1, UID).keep == "another filesystem"


def test_a_file_that_vanishes_is_skipped(root: Path) -> None:
    """A unit deleted while it is read counts as empty."""
    assert cs.look(root / "gone", root.stat().st_dev, UID).size == 0


def test_published_repo_leaves_no_bundle(root: Path, proc: Path) -> None:
    """Nothing is saved when the remote has all commits."""
    _published(root / "clone")
    assert "saved the work of 0 git trees" in _sweep(root, proc)
    assert not (root / "clone").exists()
    assert not (root / cs.SAVED).exists()


def test_unsaved_work_comes_back_from_the_bundle(
    root: Path, proc: Path, tmp_path: Path
) -> None:
    """Commits, stashes, changed and new files are all in the bundle."""
    clone = _published(root / "project" / "clone")
    base = tmp_path / "base"
    _git(tmp_path, "clone", "-q", str(clone), str(base))
    (clone / "data").write_text("stashed", encoding="utf-8")
    _git(clone, "stash")
    _git(clone, "switch", "-qc", "topic")
    (clone / "data").write_text("committed", encoding="utf-8")
    _git(clone, "commit", "-qam", "local")
    (clone / "data").write_text("changed", encoding="utf-8")
    (clone / "new ä").write_text("new", encoding="utf-8")
    (clone / "huge").write_bytes(b"x" * 60_000)
    assert "saved the work of 1 git trees" in _sweep(root, proc)
    assert not clone.exists()
    assert _bundles(root) == ["project__clone.bundle"]
    (note,) = (root / cs.SAVED).glob("*/*.txt")
    text = note.read_text(encoding="utf-8")
    assert "origin: https://example.invalid/x.git" in text
    assert "left out: huge" in text
    back = _restore(root, tmp_path / "back", base)
    show = "refs/back/sweep/unsaved-files"
    assert _git(back, "show", f"{show}:data") == "changed"
    assert _git(back, "show", f"{show}:new ä") == "new"
    assert _git(back, "show", "refs/back/heads/topic:data") == "committed"
    assert _git(back, "show", "refs/back/sweep/stash-0:data") == "stashed"


def test_repo_without_a_network_remote_is_saved_whole(
    root: Path, proc: Path, tmp_path: Path
) -> None:
    """A repo that is nowhere else comes back with its full history."""
    _repo(root / "only")
    _sweep(root, proc)
    back = _restore(root, tmp_path / "back")
    assert _git(back, "log", "--format=%s", "refs/back/heads/main") == "first"


def test_only_big_new_files_leave_a_note(root: Path, proc: Path) -> None:
    """A note without a bundle names the new files that were too big."""
    clone = _published(root / "clone")
    (clone / "huge").write_bytes(b"x" * 60_000)
    _sweep(root, proc)
    assert not _bundles(root)
    (note,) = (root / cs.SAVED).glob("*/*.txt")
    assert "left out: huge" in note.read_text(encoding="utf-8")


def test_bare_repos(root: Path, proc: Path) -> None:
    """A mirror of a network repo just goes; any other bare repo is saved."""
    mirror = _published(root / "a" / "src")
    for name in ("mirror.git", "own.git"):
        _git(root, "clone", "-q", "--bare", str(mirror), str(root / name))
    url = "https://example.invalid/x.git"
    _git(root / "mirror.git", "remote", "set-url", "origin", url)
    _sweep(root, proc)
    assert _bundles(root) == ["own.git.bundle"]
    assert _sweep(root, proc).startswith("removed 0 ")
    assert _bundles(root) == ["own.git.bundle"]


def test_worktree_leaves_its_repo_clean(root: Path, proc: Path, tmp_path: Path) -> None:
    """The repo forgets the worktree; a commit on no branch is saved."""
    owner = _repo(tmp_path / "owner")
    clean, loose = root / "p" / "clean", root / "p" / "loose"
    _git(owner, "worktree", "add", "-qb", "topic", str(clean))
    _git(owner, "worktree", "add", "-q", "--detach", str(loose))
    (loose / "data").write_text("loose", encoding="utf-8")
    _git(loose, "commit", "-qam", "on no branch")
    _sweep(root, proc)
    assert not clean.exists()
    assert not loose.exists()
    assert _git(owner, "worktree", "list", "--porcelain").count("worktree ") == 1
    assert _git(owner, "for-each-ref", "refs/sweep") == ""
    assert _bundles(root) == ["p__loose.bundle"]


def test_locked_worktree_and_owner_of_a_live_one_stay(
    root: Path, proc: Path, tmp_path: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    """A lock keeps a worktree; a worktree elsewhere keeps its repo."""
    owner = _repo(tmp_path / "owner")
    locked = root / "p" / "locked"
    _git(owner, "worktree", "add", "-qb", "topic", str(locked))
    _git(owner, "worktree", "lock", str(locked))
    here = _repo(root / "here")
    _git(here, "worktree", "add", "-qb", "topic", str(tmp_path / "away"))
    assert _sweep(root, proc).endswith("kept: 2 failed")
    assert locked.exists()
    assert here.exists()
    assert "is a worktree of" in capsys.readouterr().out


def test_broken_trees_go_as_plain_folders(root: Path, proc: Path) -> None:
    """A worktree whose repo is gone and an empty .git hold no git work."""
    lost = _folder(root / "p" / "lost")
    (lost / ".git").write_text("gitdir: /nowhere/x\n", encoding="utf-8")
    (_folder(root / "p" / "cut") / ".git").mkdir()
    assert _sweep(root, proc).startswith("removed 2 ")


def test_repo_inside_a_repo_is_saved_on_its_own(root: Path, proc: Path) -> None:
    """The outer snapshot skips the inner repo, which gets its own bundle."""
    outer = _published(root / "outer")
    _repo(outer / "inner")
    _sweep(root, proc)
    assert _bundles(root) == ["outer__inner.bundle"]


def test_command_line(root: Path, capsys: pytest.CaptureFixture[str]) -> None:
    """The dry run reads the real /proc and deletes nothing."""
    _folder(root / "x")
    assert cs.main(["--dry-run", "--days", "0", str(root)]) == 0
    assert "would remove 1 " in capsys.readouterr().out
    assert (root / "x").exists()
