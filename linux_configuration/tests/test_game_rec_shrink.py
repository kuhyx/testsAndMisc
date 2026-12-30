"""Tests for linux_configuration/gaming/game_rec_shrink.py, on real tiny videos."""

from __future__ import annotations

import os
from pathlib import Path
import shutil
import subprocess
import time

import game_rec_shrink as grs
import pytest

pytestmark = pytest.mark.skipif(not shutil.which("ffmpeg"), reason="needs ffmpeg")
WEEK_AGO = time.time() - 8 * grs.DAY


@pytest.fixture(scope="module", name="sample")
def made_sample(tmp_path_factory: pytest.TempPathFactory) -> Path:
    """Return two seconds of a lossless picture with two sound tracks."""
    path = tmp_path_factory.mktemp("sample") / "sample.mkv"
    tone = ("-f", "lavfi", "-i", "sine=duration=2")
    picture = "testsrc2=size=320x180:rate=60:duration=2"
    subprocess.run(
        (
            *("ffmpeg", "-v", "error", "-f", "lavfi", "-i", picture, *tone, *tone),
            *("-map", "0", "-map", "1", "-map", "2", "-c:v", "ffv1"),
            *("-c:a", "libopus", str(path)),
        ),
        check=True,
    )
    return path


@pytest.fixture(name="video")
def old_video(tmp_path: Path, sample: Path) -> Path:
    """Return a copy of the sample that was recorded eight days ago."""
    folder = tmp_path / "recordings"
    folder.mkdir()
    video = folder / "dusk-20261204-085022.mkv"
    shutil.copy(sample, video)
    os.utime(video, (WEEK_AGO, WEEK_AGO))
    return video


def test_an_old_video_gets_small_and_keeps_its_tracks_length_and_time(
    video: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    """The name and mtime stay; a second night leaves the file alone."""
    before, size = grs.probe(video), video.stat().st_size
    (video.parent / "cut-off.mkv.part").write_bytes(b"x")
    assert grs.main([str(video.parents[1])]) == 0
    after = grs.probe(video)
    assert (after.codec, after.kinds) == ("av1", before.kinds)
    assert abs(after.seconds - before.seconds) < grs.SLACK_S
    assert video.stat().st_size < size
    assert abs(video.stat().st_mtime - WEEK_AGO) < 1
    assert [*video.parent.iterdir()] == [video]
    assert f"recordings/{video.name}: saved" in capsys.readouterr().out
    small = video.read_bytes()
    grs.main([str(video.parents[1])])
    assert video.read_bytes() == small


def test_a_dry_run_changes_nothing(
    video: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    """It names the codec and the size of what is due."""
    old = video.read_bytes()
    assert grs.main(["--dry-run", str(video.parents[1])]) == 0
    assert video.read_bytes() == old
    assert f"{video.name}: ffv1" in capsys.readouterr().out


def test_new_marked_and_keep_videos_are_not_due(video: Path) -> None:
    """Only a week-old video without a mark is looked at."""
    for name in ("new.mkv", "best.keep.mkv", "marked.mkv"):
        shutil.copy2(video, video.with_name(name))
    os.utime(video.with_name("new.mkv"))
    os.setxattr(video.with_name("marked.mkv"), grs.MARK, b"kept")
    assert grs.due(video.parent, time.time()) == [video]


@pytest.mark.parametrize(
    ("after", "why"),
    [
        (grs.Info("av1", 2.0, ["video"]), "tracks"),
        (grs.Info("av1", 0.5, ["video", "audio", "audio"]), "0 s instead of 2 s"),
        (grs.Info("av1", 2.0, ["video", "audio", "audio"]), "gets no smaller"),
    ],
)
def test_a_bad_result_never_replaces_the_video(
    video: Path,
    monkeypatch: pytest.MonkeyPatch,
    capsys: pytest.CaptureFixture[str],
    after: grs.Info,
    why: str,
) -> None:
    """The original stays byte for byte, and is marked."""
    old = video.read_bytes()
    before = grs.probe(video)

    def fake_encode(_video: Path, part: Path, _profile: grs.Profile) -> None:
        part.write_bytes(old + b"more")

    monkeypatch.setattr(grs, "encode", fake_encode)
    monkeypatch.setattr(grs, "probe", lambda p: before if p == video else after)
    grs.main([str(video.parents[1])])
    assert video.read_bytes() == old
    assert why in capsys.readouterr().out
    assert os.listxattr(video) == [grs.MARK]
    assert [*video.parent.iterdir()] == [video]


def test_a_broken_file_and_one_without_a_picture_stay(
    video: Path, sample: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    """A dry run says so, too, and leaves no mark."""
    video.write_bytes(b"no video")
    os.utime(video, (WEEK_AGO, WEEK_AGO))
    sound = video.with_name("sound.mkv")
    cmd = ("ffmpeg", "-v", "error", "-i", str(sample), "-map", "0:a", "-c", "copy")
    subprocess.run((*cmd, str(sound)), check=True)
    os.utime(sound, (WEEK_AGO, WEEK_AGO))
    grs.main(["--dry-run", str(video.parents[1])])
    out = capsys.readouterr().out
    assert "ffprobe failed" in out
    assert "no video track" in out
    assert not os.listxattr(video)


def test_the_installer_puts_the_job_where_every_build_outranks_it(
    tmp_path: Path,
) -> None:
    """An idle weight on the service alone would rank it only inside app.slice."""
    stub = tmp_path / "bin" / "systemctl"
    stub.parent.mkdir()
    stub.write_text("#!/bin/sh\n")
    stub.chmod(0o755)
    installer = Path(grs.__file__).with_name("install_game_rec_shrink.sh")
    env = {"HOME": str(tmp_path), "PATH": f"{stub.parent}:{os.environ['PATH']}"}
    subprocess.run(("/bin/bash", str(installer)), env=env, check=True)
    units = tmp_path / ".config" / "systemd" / "user"
    assert "\nSlice=idle.slice\n" in (units / "game-rec-shrink.service").read_text()
    assert "\nCPUWeight=idle\nIOWeight=1\n" in (units / "idle.slice").read_text()
