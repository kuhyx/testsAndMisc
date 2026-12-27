"""Tests for linux_configuration/fixes/tmp_sweep.py (the /tmp cleaner).

Every test sweeps its own directory with a made-up /proc. A file's change time
cannot be set back, so the tests move the clock forward instead.
"""

from __future__ import annotations

import os
from pathlib import Path
import socket
import time

import pytest
import tmp_sweep as ts

LATER = ts.IDLE + 60
UID = os.getuid()


@pytest.fixture(name="root")
def swept_root(tmp_path: Path) -> Path:
    """Return the directory to sweep."""
    path = tmp_path / "swept"
    path.mkdir()
    return path


@pytest.fixture(name="proc")
def empty_proc(tmp_path: Path) -> Path:
    """Return a /proc without processes."""
    path = tmp_path / "proc"
    (path / "net").mkdir(parents=True)
    (path / "self").mkdir()
    return path


def _entry(root: Path, name: str, text: str = "x" * 100) -> Path:
    path = root / name
    (path / "deep").mkdir(parents=True)
    (path / "deep" / "file").write_text(text, encoding="utf-8")
    return path


def _process(proc: Path, pid: int = 4242, cwd: str = "/", **files: str) -> Path:
    one = proc / str(pid)
    (one / "fd").mkdir(parents=True)
    (one / "cwd").symlink_to(cwd)
    for name, text in files.items():
        (one / name).write_text(text, encoding="utf-8")
    return one


def _sweep(root: Path, proc: Path, later: float = LATER) -> str:
    return ts.sweep(root, proc, time.time() + later, dry_run=False)


def test_unused_goes_and_touched_stays(root: Path, proc: Path) -> None:
    """An idle directory, file and dead link go; a file read lately stays."""
    _entry(root, "old")
    (root / "log").write_text("x", encoding="utf-8")
    (root / "link").symlink_to("/nowhere")
    young = _entry(root, "young")
    read = young / "deep" / "file"
    os.utime(read, (time.time() + LATER, read.stat().st_mtime))
    assert _sweep(root, proc).startswith("removed 3 of 4 entries")
    assert list(root.iterdir()) == [young]


def test_nothing_goes_before_the_idle_time(root: Path, proc: Path) -> None:
    """Fresh files stay, whatever their contents' own dates say."""
    unpacked = _entry(root, "unpacked") / "deep" / "file"
    os.utime(unpacked, (0, 0))  # an archive's old date
    summary = _sweep(root, proc, later=ts.IDLE - 60)
    assert summary == "removed 0 of 1 entries, 0 MB; idle but kept: none"


def test_the_time_the_pc_was_off_is_not_idle_time(root: Path, proc: Path) -> None:
    """A restart after a night off must not cost a session its files in /tmp."""
    kept = _entry(root, "of-a-session")
    started = int(time.time() + LATER)
    (proc / "stat").write_text(f"cpu  1 2\nbtime {started}\n", encoding="utf-8")
    assert _sweep(root, proc, LATER + 60).startswith("removed 0 of 1")
    assert kept.exists()
    assert _sweep(root, proc, 2 * LATER).startswith("removed 1 of 1")


@pytest.mark.parametrize(
    "files",
    [
        {"cmdline": "bash\0-c\0cat '{root}/a b'; ls"},
        {"environ": "PATH={root}/a b:/usr/bin\0HOME=/"},
        {"maps": "7f00-7f01 r--p 0 00:28 5 {root}/a b/lib.so (deleted)\n"},
        {"cwd": "{root}/a b/deep"},
        {"cwd": "{root}", "cmdline": "python3\0./a b/deep/file"},
    ],
)
def test_what_a_process_names_stays(
    root: Path, proc: Path, files: dict[str, str]
) -> None:
    """Each way to name "a b" keeps it, and "a", which it may also mean."""
    used = _entry(root, "a b")
    _entry(root, "a")
    _entry(root, "a bc")
    _process(proc, **{key: text.format(root=root) for key, text in files.items()})
    assert "idle but kept: 2 in use" in _sweep(root, proc)
    assert used.exists()
    assert not (root / "a bc").exists()


def test_open_files_sockets_and_bind_mounts_stay(root: Path, proc: Path) -> None:
    """An open file, a bound socket and a container's mount count as use."""
    opened, bound, mounted = (_entry(root, name) for name in ("fd", "sock", "mount"))
    dev = root.stat().st_dev
    device = f"{os.major(dev)}:{os.minor(dev)}"
    one = _process(
        proc, mountinfo=f"54 33 {device} /mount /in rw\n55 33 0:1 /other / rw\nodd\n"
    )
    (one / "fd" / "3").symlink_to(opened / "deep" / "file")
    (proc / "net" / "unix").write_text(f"0: 2 0 1 {bound}/s\n", encoding="utf-8")
    _entry(root, "other")
    assert "removed 1 of 4" in _sweep(root, proc)
    assert all(path.exists() for path in (opened, bound, mounted))


def test_an_unreadable_process_is_skipped(root: Path, proc: Path) -> None:
    """Another user's process shows nothing; the sweep goes on."""
    (proc / "17").mkdir()
    _entry(root, "old")
    assert "removed 1 of 1" in _sweep(root, proc)


def test_pid_files_and_pid_names_stay_while_the_process_runs(
    root: Path, proc: Path
) -> None:
    """X closes its lock file at once: only the PID inside shows it is in use."""
    _process(proc)
    lock = root / ".X99-lock"
    lock.write_text("      4242\n", encoding="utf-8")
    pipe = root / "clr-debug-pipe-4242-in"
    os.mkfifo(pipe)
    (root / ".X1-lock").write_text("      5151\n", encoding="utf-8")
    (root / "words").write_text("abc", encoding="utf-8")
    (root / "bytes").write_bytes(b"\xff\xfe")
    before = lock.stat().st_atime_ns
    assert "removed 3 of 5" in _sweep(root, proc)
    assert sorted(root.iterdir()) == [lock, pipe]
    assert lock.stat().st_atime_ns == before


def test_another_users_process_is_not_the_owner(root: Path, proc: Path) -> None:
    """A file that says "1" does not stay because PID 1 always runs."""
    _process(proc, pid=1)
    path = root / "version"
    path.write_text("1", encoding="utf-8")
    assert ts.of_running_process(path, proc, UID)
    assert not ts.of_running_process(path, proc, UID + 1)


def test_git_repos_and_other_users_files_stay(root: Path, proc: Path) -> None:
    """A repo may hold the only copy of work; others' files are not ours."""
    (_entry(root, "clone") / "deep" / ".git").mkdir()
    assert "0 of 1 entries, 0 MB; idle but kept: 1 git repo" in _sweep(root, proc)
    entry = ts.look(root / "clone", root.stat().st_dev, UID + 1)
    assert entry.keep == "another user's"


def test_a_mounted_filesystem_is_not_entered(root: Path) -> None:
    """Deleting through a mount would delete another disk's files."""
    entry = ts.look(_entry(root, "mnt"), root.stat().st_dev + 1, UID)
    assert entry.keep == "another filesystem"


def test_a_file_that_vanishes_is_no_error(
    root: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Programs delete their files while the sweep looks."""
    path = _entry(root, "old")
    monkeypatch.setattr(ts, "_walk", lambda _: [path / "gone", path])
    assert ts.look(path, root.stat().st_dev, UID).touched > 0


def test_read_only_directories_go(root: Path, proc: Path) -> None:
    """Go's module cache is read-only, which stops a plain rmtree."""
    path = _entry(root, "gopath")
    (path / "deep").chmod(0o500)
    assert "removed 1 of 1" in _sweep(root, proc)
    assert not path.exists()


def test_a_failed_delete_is_reported(
    root: Path, proc: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """One entry that cannot go does not stop the others."""
    for name in ("one", "two"):
        _entry(root, name)

    def _refuse(path: Path) -> None:
        if path.name == "one":
            raise PermissionError

    monkeypatch.setattr(ts, "remove", _refuse)
    summary = _sweep(root, proc)
    assert "removed 1 of 2" in summary
    assert "1 PermissionError" in summary


def test_dry_run_deletes_nothing(
    root: Path, capsys: pytest.CaptureFixture[str], monkeypatch: pytest.MonkeyPatch
) -> None:
    """The command line lists what would go and leaves it."""
    path = _entry(root, "old")
    now = time.time() + LATER
    monkeypatch.setattr(ts.time, "time", lambda: now)
    monkeypatch.setattr(Path, "is_mount", lambda _: True)
    assert ts.main(["--dry-run", str(root)]) == 0
    out = capsys.readouterr().out
    assert str(path) in out
    assert "would remove 1 of 1" in out
    assert path.exists()


def test_a_directory_without_its_own_mount_is_left_alone(
    root: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    """When /tmp's disk image did not mount, the sweep deletes nothing."""
    assert ts.main([str(root)]) == 1
    assert "left alone" in capsys.readouterr().err


def test_a_real_socket_in_use_stays(root: Path) -> None:
    """The real /proc shows a listening socket's path."""
    path = root / "s"
    with socket.socket(socket.AF_UNIX) as server:
        server.bind(str(path))
        names = ts.used_names(root, root.stat().st_dev, Path("/proc"))
    assert "s" in names
