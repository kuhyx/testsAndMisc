#!/usr/bin/env python3
"""Delete big folders in ~/data/claude-scratch that nobody uses any more.

Sessions put clones, worktrees, builds and captures there and never clean up:
on 2026-12-30 it held 96 GB, most of it one to eight weeks old.

A unit is a file or folder directly in the scratch folder, or directly in one
of its folders. It goes when it is at least MIN_BYTES big and nothing in it was
changed for --days days. Small notes, scripts and pictures stay. A unit stays,
too, when

- it, or the folder it is in, has a file named ``.keep`` (say why in it);
- a running process names it (see tmp_sweep.used_names);
- it holds another user's files or another filesystem;
- its unsaved git work could not be saved, or a worktree elsewhere needs it.

Work that is only in a git tree (commits not on a remote, stashes, changed and
new files) goes to saved-work/<date>/ first: a git bundle and a text file that
says where it came from. New files over BIG_FILE are only listed there.

Run daily by claude-scratch-sweep.timer (install_claude_scratch_sweep.sh).

    claude_scratch_sweep.py --dry-run ROOT    print what would go
    claude_scratch_sweep.py ROOT              delete
"""

from __future__ import annotations

import argparse
from collections import Counter
from dataclasses import dataclass, field
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
from typing import TYPE_CHECKING

from tmp_sweep import remove, used_names

if TYPE_CHECKING:
    from collections.abc import Iterator, Sequence

MIN_BYTES = 20_000_000
BIG_FILE = 10_000_000
DAY = 86400.0
KEEP = ".keep"
SAVED = "saved-work"
NETWORK = ("http://", "https://", "ssh://", "git@", "git://")
NO_HOOKS = ("-c", "core.hooksPath=/dev/null", "-c", "gc.auto=0")
IDENTITY = ("-c", "user.name=claude-scratch-sweep", "-c", "user.email=sweep@localhost")


class SaveError(Exception):
    """The work in a git tree could not be saved."""


@dataclass
class Unit:
    """One file or folder that is kept or deleted as a whole."""

    path: Path
    touched: float = 0.0  # newest change of anything in it
    size: int = 0
    keep: str = ""  # why it must stay whatever its age, or ""
    trees: list[Path] = field(default_factory=list)  # git trees, outermost first


def _git(
    tree: Path, *args: str, stdin: str = "", env: dict[str, str] | None = None
) -> str:
    """Run git in ``tree`` and return its output; raise SaveError when it fails."""
    clean = {key: val for key, val in os.environ.items() if not key.startswith("GIT_")}
    done = subprocess.run(
        ["/usr/bin/git", *NO_HOOKS, "-C", str(tree), *args],
        input=stdin,
        capture_output=True,
        text=True,
        errors="surrogateescape",
        check=False,
        env=clean | (env or {}),
    )
    if done.returncode:
        reason = (done.stderr.strip().splitlines() or ["no message"])[-1]
        message = f"git {args[0]} in {tree}: {reason}"
        raise SaveError(message)
    return done.stdout.strip("\n")


def _is_git(names: Sequence[str]) -> bool:
    """Say whether a folder with these names is a git tree or a bare repo."""
    return ".git" in names or {"HEAD", "objects", "refs"} <= set(names)


def look(path: Path, dev: int, uid: int) -> Unit:
    """Read the age, size and git trees of one unit, never through a symlink."""
    unit = Unit(path)

    def count(one: Path) -> bool:
        try:
            info = one.lstat()
        except FileNotFoundError:
            return False
        if info.st_dev != dev:
            unit.keep = "another filesystem"
            return False
        if info.st_uid != uid:
            unit.keep = unit.keep or "another user's"
        unit.touched = max(unit.touched, info.st_mtime, info.st_ctime)
        unit.size += info.st_blocks * 512
        return True

    count(path)
    if path.is_symlink():
        return unit
    for top, dirs, names in os.walk(path):
        here = Path(top)
        if here.name != ".git" and _is_git([*dirs, *names]):
            unit.trees.append(here)
        if KEEP in names and here == path:
            unit.keep = unit.keep or KEEP
        for name in names:
            count(here / name)
        dirs[:] = [name for name in dirs if count(here / name)]
    return unit


def units(root: Path) -> Iterator[Unit]:
    """Yield every unit under ``root``.

    A folder that is a git tree is one unit; else each thing in it is one.
    """
    dev, uid = root.stat().st_dev, os.getuid()
    for top in sorted(root.iterdir()):
        if top.name == SAVED:
            continue
        if top.is_symlink() or not top.is_dir():
            yield look(top, dev, uid)
            continue
        names = [one.name for one in top.iterdir()]
        if KEEP in names:
            yield Unit(top, keep=KEEP)
        elif _is_git(names):
            yield look(top, dev, uid)
        else:
            for name in sorted(names):
                yield look(top / name, dev, uid)


def _works(tree: Path) -> bool:
    """Say whether git can read ``tree`` itself (not a repo around it).

    A worktree whose repo is gone and a cut-down copy of a .git folder hold no
    work that git could give back.
    """
    try:
        found = _git(tree, "rev-parse", "--absolute-git-dir")
        _git(tree, "rev-parse", "--verify", "-q", "HEAD^{commit}")
    except SaveError:
        return False
    return Path(found).is_relative_to(tree) or (tree / ".git").is_file()


def _snapshot(tree: Path) -> tuple[str, list[str]]:
    """Commit the changed and new files of ``tree`` beside its branches.

    Return the commit ("" when there is nothing to save) and the big new files
    it leaves out. The tree and its own index stay as they are.
    """
    if _git(tree, "rev-parse", "--is-bare-repository") == "true":
        return "", []
    new = _git(tree, "ls-files", "-o", "--exclude-standard", "-z").split("\0")
    small: list[str] = []
    big: list[str] = []
    for name in filter(None, new):
        path = tree / name
        if name.endswith("/") or not (path.is_file() or path.is_symlink()):
            continue  # a repo inside this one: it is a tree of its own
        (big if path.lstat().st_size > BIG_FILE else small).append(name)
    with tempfile.TemporaryDirectory() as folder:
        env = {"GIT_INDEX_FILE": f"{folder}/index"}
        _git(tree, "read-tree", "HEAD", env=env)
        _git(tree, "add", "-u", env=env)
        if small:
            listing = "\0".join(small)
            _git(tree, "update-index", "--add", "-z", "--stdin", stdin=listing, env=env)
        content = _git(tree, "write-tree", env=env)
    if content == _git(tree, "rev-parse", "HEAD^{tree}"):
        return "", big
    message = "Unsaved files, saved by claude_scratch_sweep.py"
    return (
        _git(tree, *IDENTITY, "commit-tree", content, "-p", "HEAD", "-m", message),
        big,
    )


def _remote_url(tree: Path) -> str:
    """Return the origin's URL, "" when there is none."""
    try:
        return _git(tree, "config", "--get", "remote.origin.url")
    except SaveError:
        return ""


def save(tree: Path, name: str, saved: Path) -> bool:
    """Bundle the work that is only in ``tree``; say whether there was any."""
    url = _remote_url(tree)
    linked = (tree / ".git").is_file()
    if not linked and not (tree / ".git").exists() and url.startswith(NETWORK):
        return False  # a bare mirror
    refs = {}
    snapshot, big = _snapshot(tree)
    if snapshot:
        refs["refs/sweep/unsaved-files"] = snapshot
    refs["refs/sweep/head"] = _git(tree, "rev-parse", "HEAD")
    if not linked:  # the branches and stashes of a worktree live on in its repo
        stashes = (
            _git(tree, "log", "-g", "--format=%H", "refs/stash", "--")
            if (_git(tree, "for-each-ref", "refs/stash"))
            else ""
        )
        for number, commit in enumerate(stashes.split()):
            refs[f"refs/sweep/stash-{number}"] = commit
    known = ["--not", "--remotes", "--tags"] if url.startswith(NETWORK) else []
    if linked:
        known = ["--not", "--branches", "--remotes", "--tags"]
    wanted = [*refs, *([] if linked else ["--branches"])]
    for ref, commit in refs.items():
        _git(tree, "update-ref", ref, commit)
    try:
        if not big and _git(tree, "rev-list", "--count", *wanted, *known) == "0":
            return False
        saved.mkdir(parents=True, exist_ok=True)
        note = [
            f"from: {tree}",
            f"origin: {url or 'none'}",
            *(f"left out: {one}" for one in big),
        ]
        if _git(tree, "rev-list", "--count", *wanted, *known) != "0":
            bundle = saved / f"{name}.bundle"
            _git(tree, "bundle", "create", str(bundle), *wanted, *known)
            _git(tree, "bundle", "verify", str(bundle))
            note.append(_git(tree, "bundle", "list-heads", str(bundle)))
        text = "\n".join(note) + "\n"
        (saved / f"{name}.txt").write_text(text, encoding="utf-8", errors="replace")
    finally:
        for ref in refs:
            _git(tree, "update-ref", "-d", ref)
    return True


def release(unit: Unit, root: Path, saved: Path) -> int:
    """Save the git work in ``unit`` and take its worktrees off their repos.

    Return how many trees had work to save. Raise SaveError when the unit must
    stay: nothing of it is deleted then, but for worktrees already released.
    """
    trees = [tree for tree in unit.trees if _works(tree)]
    for tree in trees:
        if not (tree / ".git").is_file():
            rows = _git(tree, "worktree", "list", "--porcelain").splitlines()
            for row in rows:
                other = Path(row.removeprefix("worktree "))
                if (
                    row.startswith("worktree ")
                    and other.exists()
                    and not other.is_relative_to(unit.path)
                ):
                    message = f"{other} is a worktree of {tree}"
                    raise SaveError(message)
    count = sum(
        save(tree, "__".join(tree.relative_to(root).parts), saved) for tree in trees
    )
    for tree in reversed(trees):  # the innermost first
        if "/worktrees/" in _git(tree, "rev-parse", "--absolute-git-dir"):
            owner = Path(
                _git(tree, "rev-parse", "--path-format=absolute", "--git-common-dir")
            )
            _git(owner, "worktree", "remove", "--force", str(tree))
    return count


class InUse:
    """Tells which units a running process names."""

    def __init__(self, root: Path, proc: Path) -> None:
        """Read what every process has open or names under ``root``."""
        self._root, self._proc, self._dev = root, proc, root.stat().st_dev
        self._names = {root: used_names(root, self._dev, proc)}

    def __call__(self, name: Path) -> bool:
        """Say whether the unit ``name`` (relative to the root) is in use."""
        folder = self._root
        for part in name.parts:
            if folder not in self._names:
                self._names[folder] = used_names(folder, self._dev, self._proc)
            if part not in self._names[folder]:
                return False
            folder /= part
        return True


def sweep(root: Path, proc: Path, now: float, *, idle: float, dry_run: bool) -> str:
    """Delete the unused units of ``root``; return one line that sums it up."""
    old = [
        unit
        for unit in units(root)
        if unit.keep or (unit.size >= MIN_BYTES and now - unit.touched > idle)
    ]
    in_use = InUse(root, proc)
    saved = root / SAVED / time.strftime("%Y-%m-%d", time.localtime(now))
    kept: Counter[str] = Counter()
    gone = freed = trees = 0
    for unit in old:
        name = unit.path.relative_to(root)
        why = unit.keep or ("in use" if in_use(name) else "")
        if not why and dry_run:
            sys.stdout.write(f"{unit.size / 1e6:9.1f} MB  {name}\n")
        elif not why:
            try:
                trees += release(unit, root, saved)
                if unit.path.exists():  # a worktree is gone already
                    remove(unit.path)
                sys.stdout.write(f"{unit.size / 1e6:9.1f} MB  {name}\n")
            except (OSError, SaveError) as error:
                sys.stdout.write(f"kept {name}: {error}\n")
                why = "failed"
        if why:
            kept[why] += 1
            continue
        gone += 1
        freed += unit.size
    verb = "would remove" if dry_run else "removed"
    rest = ", ".join(f"{count} {why}" for why, count in sorted(kept.items()))
    return (
        f"{verb} {gone} folders and files, {freed / 1e6:.0f} MB; saved the work of"
        f" {trees} git trees; kept: {rest or 'none'}"
    )


def main(argv: Sequence[str] | None = None) -> int:
    """Sweep one folder once."""
    parser = argparse.ArgumentParser(description="Delete unused scratch folders.")
    parser.add_argument("--dry-run", action="store_true", help="delete nothing")
    parser.add_argument("--days", type=float, default=7.0, help="idle time (7)")
    parser.add_argument("root", type=Path, help="the folder to clean")
    args = parser.parse_args(argv)
    summary = sweep(
        args.root.resolve(),
        Path("/proc"),
        time.time(),
        idle=args.days * DAY,
        dry_run=args.dry_run,
    )
    sys.stdout.write(f"{summary}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
