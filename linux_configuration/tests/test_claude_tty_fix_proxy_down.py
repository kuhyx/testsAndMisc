"""Tests for _claude_strip_proxy_up in linux_configuration/zsh/claude-tty-fix.zsh.

When cc_strip_proxy stays down after the restart attempt, the wrapper prints the
unit's last error lines from the journal (or says why there are none) and returns
1. curl, systemctl, sleep and journalctl are fakes on a private PATH, so no real
service, network or journal is touched.

Copyright (c) kuhy.
"""

from __future__ import annotations

import os
from pathlib import Path
import shutil
import subprocess
import time

import pytest

pytestmark = pytest.mark.skipif(
    shutil.which("zsh") is None or shutil.which("timeout") is None,
    reason="zsh and coreutils timeout needed",
)

SCRIPT = Path(__file__).resolve().parents[1] / "zsh" / "claude-tty-fix.zsh"
ERRS = "Nov 29 09:55:01 cc-strip-proxy[1]: boom one\nNov 29 09:55:02 cc-strip-proxy[1]: boom two\n"


def _run(tmp_path: Path, *, curl_rc: int, journal: str) -> tuple[int, str, str, float]:
    """Call _claude_strip_proxy_up; (rc, stderr, fake call log, seconds)."""
    bin_dir = tmp_path / "bin"
    bin_dir.mkdir()
    log = tmp_path / "calls.log"
    real_sleep = shutil.which("sleep")
    fakes = {
        "curl": f'echo "curl $*" >> "$CALLS"; exit {curl_rc}',
        "systemctl": 'echo "systemctl $*" >> "$CALLS"',
        "sleep": ":",  # the 30 x 0.1 s retry loop, made instant
        "journalctl": f'echo "journalctl $*" >> "$CALLS"; {journal}',
    }
    for name, body in fakes.items():
        p = bin_dir / name
        p.write_text(f"#!/bin/sh\n{body}\n")
        p.chmod(0o755)
    (tmp_path / "errs.txt").write_text(ERRS)
    env = {
        "HOME": str(tmp_path),
        "PATH": f"{bin_dir}{os.pathsep}{os.environ['PATH']}",
        "CALLS": str(log),
        "REAL_SLEEP": real_sleep or "/bin/sleep",
        "ERRS": str(tmp_path / "errs.txt"),
    }
    t0 = time.monotonic()
    r = subprocess.run(
        ["zsh", "-f", "-c", f"source {SCRIPT} >/dev/null 2>&1; _claude_strip_proxy_up"],
        env=env,
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    calls = log.read_text() if log.exists() else ""
    return r.returncode, r.stderr, calls, time.monotonic() - t0


def test_up_says_nothing_and_skips_the_journal(tmp_path: Path) -> None:
    rc, err, calls, _ = _run(tmp_path, curl_rc=0, journal='cat "$ERRS"')
    assert (rc, err) == (0, "")
    assert "journalctl" not in calls
    assert "systemctl" not in calls


def test_down_prints_the_units_last_error_lines(tmp_path: Path) -> None:
    rc, err, calls, _ = _run(tmp_path, curl_rc=7, journal='cat "$ERRS"')
    assert rc == 1
    assert "systemctl --user restart cc-strip-proxy.service" in calls
    jl = next(line for line in calls.splitlines() if line.startswith("journalctl"))
    for arg in ("--user", "-u cc-strip-proxy.service", "-b", "-p err", "-n 5"):
        assert arg in jl
    assert "claude: cc_strip_proxy is down." in err
    assert "last errors of cc-strip-proxy.service" in err
    assert "  Nov 29 09:55:01 cc-strip-proxy[1]: boom one\n" in err
    assert "  Nov 29 09:55:02 cc-strip-proxy[1]: boom two\n" in err
    assert "cc_strip_ctl.py doctor" in err


def test_down_with_an_empty_journal_says_so(tmp_path: Path) -> None:
    rc, err, _, _ = _run(tmp_path, curl_rc=7, journal=":")
    assert rc == 1
    assert "no error lines from cc-strip-proxy.service in the journal this boot" in err
    assert "last errors" not in err


def test_a_hanging_journalctl_is_cut_off_and_reported(tmp_path: Path) -> None:
    rc, err, _, secs = _run(tmp_path, curl_rc=7, journal='exec "$REAL_SLEEP" 5')
    assert rc == 1
    assert "journalctl did not answer within 0.2 s" in err
    assert secs < 3  # not the 5 s the fake would hang
