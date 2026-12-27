#!/usr/bin/env python3
"""Delete what nobody uses any more from /tmp.

/tmp has a size limit (fix_tmp_space.sh). On 2026-12-24 it was full of leftovers
of many sessions, and commands that logged there failed without a message. The
system's own cleaner waits 10 days; /tmp fills within hours.

An entry directly under /tmp goes when nothing in it was read, written or
created for IDLE seconds since the PC started: a night switched off is not idle
time, and the sessions that come back need their files. It stays when

- a process names it: command line, environment, working directory, an open or
  mapped file, a bound socket, a bind mount;
- it is named after a running process or holds its PID (X locks, PID files:
  the owner closes the file, so nothing else shows that it is in use);
- it holds a git repo (maybe with work that exists nowhere else), another
  user's files, or another mounted filesystem.

Run every half hour by tmp-sweep.timer (install_tmp_sweep.sh).

    tmp_sweep.py /tmp              delete
    tmp_sweep.py --dry-run /tmp    print what would go, delete nothing
"""

from __future__ import annotations

import argparse
from collections import Counter
from dataclasses import dataclass
import os
from pathlib import Path
import re
import shutil
import stat
import sys
import time
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from collections.abc import Iterator, Sequence

IDLE = 3 * 3600.0
PID_FILE_BYTES = 16  # "%10d\n" is 11
NAME_CHARS = re.compile(r"[\w.+-]")
PID_IN_NAME = re.compile(r"\d{4,}")
MOUNT_FIELDS = 4  # id, parent, major:minor, root


@dataclass(frozen=True)
class Entry:
    """One thing directly under the swept directory."""

    path: Path
    touched: float  # newest access, change or creation of anything in it
    size: int
    keep: str  # why it must stay whatever its age, or ""


def _walk(path: Path) -> Iterator[Path]:
    """Yield ``path`` and everything under it, never through a symlink."""
    yield path
    for top, dirs, names in os.walk(path):
        for name in (*dirs, *names):
            yield Path(top) / name


def look(path: Path, dev: int, uid: int) -> Entry:
    """Read the age, size and contents of one entry.

    A directory's own access time says nothing: this very walk sets it.
    """
    touched, size, keep = 0.0, 0, ""
    for one in _walk(path):
        try:
            info = one.lstat()
        except FileNotFoundError:
            continue
        if info.st_dev != dev:
            return Entry(path, touched, size, "another filesystem")
        if info.st_uid != uid:
            keep = "another user's"
        elif one.name == ".git":
            keep = keep or "git repo"
        touched = max(touched, info.st_mtime, info.st_ctime)
        if stat.S_ISREG(info.st_mode):
            touched = max(touched, info.st_atime)
        size += info.st_blocks * 512
    return Entry(path, touched, size, keep)


def names_in(text: str, root: Path) -> set[str]:
    """Return every name directly under ``root`` that ``text`` may mean.

    A name can hold spaces and a command line can quote or join paths, so each
    prefix that ends where a name could end counts. A wrong extra name only
    keeps an entry for longer.
    """
    names: set[str] = set()
    for rest in text.split(f"{root}/")[1:]:
        part = re.split(r"[/\0\n]", rest.lstrip("/")[:256], maxsplit=1)[0]
        names.update(
            part[:end]
            for end in range(1, len(part) + 1)
            if end == len(part) or not NAME_CHARS.match(part[end])
        )
    return names


def _read(path: Path) -> str:
    """Return a /proc file's text, "" when it is gone or not ours to read."""
    try:
        return path.read_bytes().decode(errors="replace")
    except OSError:
        return ""


def _link(path: Path) -> str:
    """Return where a /proc link points, "" when gone or not ours to read."""
    try:
        return str(path.readlink())
    except OSError:
        return ""


def _open_files(pid: Path) -> list[str]:
    """Return the path of every file one process has open."""
    try:
        return [_link(fd) for fd in (pid / "fd").iterdir()]
    except OSError:
        return []


def _bind_mounts(pid: Path, root: Path, dev: int) -> str:
    """Return the paths under ``root`` that are mounted elsewhere (containers)."""
    device = f"{os.major(dev)}:{os.minor(dev)}"
    rows = [line.split() for line in _read(pid / "mountinfo").splitlines()]
    return "\n".join(
        f"{root}{row[3]}"
        for row in rows
        if len(row) >= MOUNT_FIELDS and row[2] == device
    )


def used_names(root: Path, dev: int, proc: Path) -> set[str]:
    """Return every name under ``root`` that a process or a socket names."""
    names = names_in(_read(proc / "net" / "unix"), root)
    for pid in proc.iterdir():
        if not pid.name.isdigit():
            continue
        command, cwd = _read(pid / "cmdline"), _link(pid / "cwd")
        texts = (
            command,
            cwd,
            _read(pid / "environ"),
            _read(pid / "maps"),
            _bind_mounts(pid, root, dev),
            *_open_files(pid),
        )
        for text in texts:
            names |= names_in(text, root)
        if cwd == str(root):  # its arguments may be relative
            for word in command.split("\0"):
                names |= names_in(f"{root}/{word.removeprefix('./')}", root)
    return names


def _number_in(path: Path) -> str:
    """Return the number a tiny file holds, else ""; its access time stays."""
    try:
        info = path.lstat()
        if not stat.S_ISREG(info.st_mode) or info.st_size > PID_FILE_BYTES:
            return ""
        descriptor = os.open(path, os.O_RDONLY | os.O_NOATIME | os.O_NOFOLLOW)
        with os.fdopen(descriptor, encoding="ascii") as file:
            text = file.read().strip()
    except OSError, ValueError:
        return ""
    return text if text.isdigit() else ""


def of_running_process(path: Path, proc: Path, uid: int) -> bool:
    """Say whether the name or a tiny file in it has the PID of a user's process.

    Only the user's own processes count: a file that just says "1" is common.
    """
    numbers = {*PID_IN_NAME.findall(path.name), *map(_number_in, _walk(path))} - {""}
    for number in numbers:
        try:
            if (proc / str(int(number))).stat().st_uid == uid:
                return True
        except OSError:
            continue
    return False


def remove(path: Path) -> None:
    """Delete one entry; a read-only directory (Go's module cache) goes too."""
    if path.is_symlink() or not path.is_dir():
        path.unlink()
        return
    for top, _, _ in os.walk(path):
        Path(top).chmod(0o700)
    shutil.rmtree(path)


def _started(proc: Path) -> float:
    """Return when this boot began, 0 when unknown."""
    found = re.search(r"^btime (\d+)$", _read(proc / "stat"), re.MULTILINE)
    return float(found[1]) if found else 0.0


def sweep(root: Path, proc: Path, now: float, *, dry_run: bool) -> str:
    """Delete the unused entries of ``root``; return one line that sums it up."""
    dev, uid = root.stat().st_dev, os.getuid()
    entries = [look(path, dev, uid) for path in root.iterdir()]
    started = _started(proc)
    idle = [one for one in entries if now - max(one.touched, started) > IDLE]
    used = used_names(root, dev, proc) if idle else set()
    kept: Counter[str] = Counter()
    gone = freed = 0
    for one in idle:
        why = one.keep
        if one.path.name in used or (
            not why and of_running_process(one.path, proc, uid)
        ):
            why = "in use"
        if not why:
            try:
                if dry_run:
                    sys.stdout.write(f"{one.size / 1e6:9.1f} MB  {one.path}\n")
                else:
                    remove(one.path)
            except OSError as error:
                why = f"{type(error).__name__}"
        if why:
            kept[why] += 1
            continue
        gone += 1
        freed += one.size
    verb = "would remove" if dry_run else "removed"
    rest = ", ".join(f"{count} {why}" for why, count in sorted(kept.items()))
    return (
        f"{verb} {gone} of {len(entries)} entries, {freed / 1e6:.0f} MB"
        f"; idle but kept: {rest or 'none'}"
    )


def main(argv: Sequence[str] | None = None) -> int:
    """Sweep one directory once."""
    parser = argparse.ArgumentParser(description="Delete unused temporary files.")
    parser.add_argument("--dry-run", action="store_true", help="delete nothing")
    parser.add_argument("root", type=Path, help="the directory to clean")
    args = parser.parse_args(argv)
    if not args.root.is_mount():
        # /tmp's own mount is missing and this is a directory on /: that has no
        # access times, and container mounts look different, so nothing is safe.
        sys.stderr.write(f"{args.root} is not a filesystem of its own; left alone\n")
        return 1
    summary = sweep(args.root, Path("/proc"), time.time(), dry_run=args.dry_run)
    sys.stdout.write(f"{summary}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
