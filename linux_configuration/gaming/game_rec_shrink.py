#!/usr/bin/env python3
"""Re-encode week-old screen recordings to small AV1 files, in place.

game_rec.sh records 4K at 60 fps (up to 63 Mbit/s) and cs2-coach 1080p with
x264: 95 GB on 2026-12-30. Each .mkv that is older than DAYS becomes AV1 at
30 fps, with all its audio tracks and the same timeline, name and mtime. The
original goes only after the new file has the same length and tracks.

A file with ".keep." in its name stays as it is. One that cannot be encoded,
or gets no smaller, stays too and is marked (xattr) so no night tries again.

    game_rec_shrink.py [--dry-run] ~/media/videos
"""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import time
from typing import TYPE_CHECKING, NamedTuple

if TYPE_CHECKING:
    from collections.abc import Sequence

DAYS = 7
DAY = 86400.0
MARK = "user.game_rec_shrink"
SLACK_S = 1.0  # the last audio packet may end a little later


class Profile(NamedTuple):
    """How the videos of one folder are encoded."""

    height: int
    crf: int


PROFILES = {"recordings": Profile(1080, 45), "cs2": Profile(720, 50)}


class ShrinkError(Exception):
    """The video stays as it is; the text says why."""


class Info(NamedTuple):
    """What ffprobe says about a video."""

    codec: str
    seconds: float
    kinds: list[str]


def _run(*cmd: str) -> str:
    done = subprocess.run(cmd, capture_output=True, text=True, check=False)
    if done.returncode != 0:
        msg = f"{cmd[0]} failed: {done.stderr.strip()[-300:]}"
        raise ShrinkError(msg)
    return done.stdout


def probe(video: Path) -> Info:
    """Return the codec, length and tracks of ``video``."""
    fields = "stream=codec_type,codec_name:format=duration"
    out = _run(
        "ffprobe", "-v", "error", "-show_entries", fields, "-of", "json", str(video)
    )
    data = json.loads(out)
    streams = data.get("streams", [])
    kinds = [s.get("codec_type", "") for s in streams]
    if "video" not in kinds:
        msg = "no video track"
        raise ShrinkError(msg)
    seconds = float(data.get("format", {}).get("duration", 0.0))
    return Info(streams[kinds.index("video")]["codec_name"], seconds, kinds)


def encode(video: Path, part: Path, profile: Profile) -> None:
    """Write the small version of ``video`` to ``part``."""
    # fps first: half of the 60 fps frames go before the scaler sees them
    picture = f"fps=30,scale=-2:'min({profile.height},ih)'"
    _run(
        *("ffmpeg", "-v", "error", "-nostdin", "-y", "-i", str(video), "-map", "0"),
        *("-vf", picture, "-c:v", "libsvtav1", "-preset", "8"),
        *("-crf", str(profile.crf), "-pix_fmt", "yuv420p10le"),
        *("-c:a", "libopus", "-b:a", "48k", "-c:s", "copy", "-f", "matroska"),
        str(part),
    )


def shrink(video: Path, profile: Profile) -> int:
    """Replace ``video`` by its small version; return the bytes saved."""
    before = probe(video)
    if before.codec == "av1":
        return 0
    part = video.with_name(f"{video.name}.part")
    old = video.stat()
    try:
        encode(video, part, profile)
        after = probe(part)
        if after.kinds != before.kinds:
            msg = f"tracks {after.kinds} instead of {before.kinds}"
            raise ShrinkError(msg)
        if abs(after.seconds - before.seconds) > SLACK_S:
            msg = f"{after.seconds:.0f} s instead of {before.seconds:.0f} s"
            raise ShrinkError(msg)
        size = part.stat().st_size
        if size >= old.st_size:
            msg = "gets no smaller"
            raise ShrinkError(msg)
        os.utime(part, ns=(old.st_atime_ns, old.st_mtime_ns))
        part.replace(video)
    finally:
        part.unlink(missing_ok=True)
    return old.st_size - size


def due(folder: Path, now: float) -> list[Path]:
    """Return the videos in ``folder`` to look at, the biggest first."""
    found = [
        video
        for video in folder.glob("*.mkv")
        if ".keep." not in video.name
        and now - video.stat().st_mtime > DAYS * DAY
        and MARK not in os.listxattr(video)
    ]
    return sorted(found, key=lambda video: -video.stat().st_size)


def main(argv: Sequence[str] | None = None) -> int:
    """Shrink every video that is due; return the exit code."""
    parser = argparse.ArgumentParser(description=(__doc__ or "").split("\n", 1)[0])
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("root", type=Path)
    args = parser.parse_args(argv)
    saved = 0
    for name, profile in PROFILES.items():
        stale = [] if args.dry_run else [*(args.root / name).glob("*.mkv.part")]
        for part in stale:
            part.unlink()  # a night that was cut off left it
        for video in due(args.root / name, time.time()):
            try:
                if args.dry_run:
                    got, word = video.stat().st_size, probe(video).codec
                else:
                    got, word = shrink(video, profile), "saved"
            except ShrinkError as err:
                sys.stdout.write(f"kept {name}/{video.name}: {err}\n")
                if not args.dry_run:
                    os.setxattr(video, MARK, b"kept")
                continue
            saved += got
            if got:
                sys.stdout.write(f"{name}/{video.name}: {word} {got / 1e6:.0f} MB\n")
                sys.stdout.flush()
    sys.stdout.write(
        f"{'to look at' if args.dry_run else 'saved'}: {saved / 1e9:.1f} GB\n"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
