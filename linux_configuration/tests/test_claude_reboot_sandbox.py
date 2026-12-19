"""A reboot of a sandbox "PC": his claude sessions come back (kuhy, 2026-12-19: "test it on some virtual
environment where you will restart it but not my pc").

The PC is a user + PID namespace (`unshare`) with its own tmux server on a private socket. Killing the
namespace's first process kills every process in it at once, as a power cut does: no SessionEnd hook runs.
The next boot is a fresh namespace with another boot id, which runs `cc_revive.py boot` as the login
autostart does. Everything else is the real code: the zsh wrapper (claude-tty-fix.zsh), the shim for shells
opened before it, and cc-token-lens cc_revive.py as the SessionStart hook. `claude` itself is a fake on a
private PATH that runs that hook as Claude Code would and then waits. systemd-run, systemctl and the
terminal emulator are fakes too.

Session A: a window, its claude running in tmux through the wrapper, then the window closed (only detached).
Session B: one the board started in `ti-s-<id8>`, mid-turn.
Session C: started from a shell that still had the old wrapper function (the shim).
After the reboot A and C open in a terminal again and land in tmux, B comes back detached as `ti-s-<id8>`
with the carry-on note.

Copyright (c) kuhy.
"""

from __future__ import annotations

import json
import os
from pathlib import Path
import shutil
import subprocess
import time
import uuid

import pytest

ZSH = Path(__file__).resolve().parents[1] / "zsh"
WRAPPER = ZSH / "claude-tty-fix.zsh"
SHIM = ZSH / "claude-old-shell-shim.zsh"
REVIVE = Path(
    os.environ.get(
        "CC_REVIVE_SCRIPT",
        Path.home() / "src/cc-token-lens/claude_setup/files/cc_revive.py",
    )
)
B_SID = "abcdef12-0000-4000-8000-000000000001"


def _ns_ok() -> bool:
    if not all(shutil.which(c) for c in ("unshare", "tmux", "zsh")):
        return False
    done = subprocess.run(
        ["unshare", "-U", "-c", "-p", "-f", "--mount-proc", "true"],
        capture_output=True,
        check=False,
    )
    return done.returncode == 0


pytestmark = pytest.mark.skipif(
    not (_ns_ok() and REVIVE.is_file()), reason="needs unshare, tmux, zsh, cc_revive.py"
)

FAKE_CLAUDE = """#!/usr/bin/env python3
import json, os, subprocess, sys, time, uuid
args = sys.argv[1:]
sid = args[args.index("--resume") + 1] if "--resume" in args else str(uuid.uuid4())
home = os.environ["HOME"]
os.makedirs(f"{home}/.claude/sessions", exist_ok=True)
with open(f"{home}/.claude/sessions/{os.getpid()}.json", "w") as f:
    json.dump({"sessionId": sid, "status": "busy"}, f)
event = {"hook_event_name": "SessionStart", "session_id": sid, "cwd": os.getcwd(), "transcript_path": ""}
env = dict(os.environ, CLAUDE_PID=str(os.getpid()), CLAUDE_CODE_ENTRYPOINT="cli")
subprocess.run([sys.executable, os.environ["CC_REVIVE_SCRIPT"]], input=json.dumps(event), text=True, env=env)
# Logged once the hook has its record: the test cuts the power as soon as all have started.
with open(os.environ["SANDBOX_LOG"], "a") as f:
    f.write(json.dumps({"sid": sid, "args": args, "tmux": os.environ.get("TMUX", ""),
                        "boot": open(os.environ["CC_REVIVE_BOOT_ID_FILE"]).read().strip()}) + "\\n")
time.sleep(3600)
"""
FAKE_TERM = """#!/usr/bin/env python3
import pty, sys
pty.spawn(sys.argv[2:] if sys.argv[1:2] == ["-e"] else sys.argv[1:])
"""
FAKE_SYSTEMD_RUN = '#!/bin/sh\nwhile [ $# -gt 0 ] && [ "$1" != -- ]; do shift; done\nshift\nexec "$@"\n'
FAKE_SYSTEMCTL = '#!/bin/sh\n[ "$1" = is-system-running ] && echo running\nexit 0\n'


class Sandbox:
    def __init__(self, root: Path) -> None:
        self.root, self.home, self.bin = root, root / "home", root / "bin"
        self.proj, self.log, self.boot_file = (
            self.home / "proj",
            root / "started.jsonl",
            root / "boot_id",
        )
        for d in (self.proj, self.bin, root / "tmp"):
            d.mkdir(parents=True)
        self.socket = f"revtest-{uuid.uuid4().hex[:8]}"
        (self.home / ".zshrc").write_text(
            f"source {WRAPPER}\n_claude_strip_proxy_up() {{ return 0 }}\n"
        )
        for name, body in (
            ("claude", FAKE_CLAUDE),
            ("term", FAKE_TERM),
            ("systemd-run", FAKE_SYSTEMD_RUN),
            ("systemctl", FAKE_SYSTEMCTL),
        ):
            (self.bin / name).write_text(body)
            (self.bin / name).chmod(0o755)
        boot = (
            Path("/proc/sys/kernel/random/boot_id").read_text().strip()
        )  # the shim's own check: this boot
        (self.bin / "shim").write_text(SHIM.read_text().replace("@BOOT_ID@", boot))
        (self.bin / "shim").chmod(0o755)
        self.env = {
            "HOME": str(self.home),
            "ZDOTDIR": str(self.home),
            "PATH": f"{self.bin}:/usr/bin:/bin",
            "TERM": "xterm-256color",
            "LANG": os.environ.get("LANG", "C.UTF-8"),
            "TMUX_TMPDIR": str(root / "tmp"),
            "CC_TMUX_SOCKET": self.socket,
            "CC_REVIVE_BOOT_ID_FILE": str(self.boot_file),
            "CC_REVIVE_SCRIPT": str(REVIVE),
            "CC_REVIVE_TERMINAL": str(self.bin / "term"),
            "SANDBOX_LOG": str(self.log),
            "CC_SHIM_REAL": str(self.bin / "claude"),
            "CLAUDE_DEBUG_LOG_OFF": "1",
        }
        self.pc: subprocess.Popen | None = None
        self.out = (root / "pc.log").open(
            "ab"
        )  # what the namespace printed, for a failure message

    def power_on(self, boot: str, script: str) -> None:
        """Boot the PC: a fresh namespace, the tmux server up (as todoimpl-tmux.service), then `script`."""
        self.boot_file.write_text(boot)
        up = f"tmux -L {self.socket} -f /dev/null new-session -d -s keep 'sleep 3600'\n{script}\nsleep 3600\n"
        self.pc = subprocess.Popen(
            [
                "unshare",
                "-U",
                "-c",
                "-p",
                "-f",
                "--mount-proc",
                "--kill-child",
                "sh",
                "-c",
                up,
            ],
            cwd=self.proj,
            env=self.env,
            stdin=subprocess.DEVNULL,
            stdout=self.out,
            stderr=subprocess.STDOUT,
        )

    def power_cut(self) -> None:
        assert self.pc is not None
        self.pc.kill()  # unshare dies, --kill-child SIGKILLs the namespace's pid 1: every process in it goes
        self.pc.wait(10)
        self.tmux("kill-server")  # nothing left to answer, but make sure
        _until(lambda: self.tmux("list-sessions").returncode != 0)

    def tmux(self, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["tmux", "-L", self.socket, *args],
            capture_output=True,
            text=True,
            env=self.env,
            timeout=10,
            check=False,
        )

    def sessions(self) -> list[str]:
        return self.tmux("list-sessions", "-F", "#{session_name}").stdout.split()

    def state(self) -> str:
        """What the PC looks like, for a timeout message."""
        return (
            f"sessions={self.sessions()} clients={_clients(self)} started={self.log.read_text() if self.log.exists() else ''}"
            f" pc.log={(self.root / 'pc.log').read_text(errors='replace')[-1500:]}"
        )

    def started(self, boot: str) -> list[dict]:
        if not self.log.exists():
            return []
        return [
            r
            for r in map(json.loads, self.log.read_text().splitlines())
            if r["boot"] == boot
        ]


def _until(cond, timeout: float = 30.0, show=None) -> None:
    deadline = time.monotonic() + timeout
    while not cond():
        assert time.monotonic() < deadline, f"timed out: {show() if show else ''}"
        time.sleep(0.1)


@pytest.fixture
def box(tmp_path: Path):
    sandbox = Sandbox(tmp_path)
    yield sandbox
    if sandbox.pc is not None and sandbox.pc.poll() is None:
        sandbox.pc.kill()
        sandbox.pc.wait(10)
    sandbox.tmux("kill-server")
    sandbox.out.close()


def test_his_sessions_come_back_after_a_power_cut(box: Sandbox) -> None:
    # the window: a pty that `timeout` kills after 8 s, as closing Terminator does (its tmux client goes)
    window_a = (
        'timeout -s KILL 8 python3 -c \'import pty; pty.spawn(["zsh", "-ic", "claude"])\' '
        "</dev/null >/dev/null 2>&1 &"
    )
    hosted_b = f"tmux -L {box.socket} new-session -d -s ti-s-{B_SID[:8]} \"zsh -ic 'claude --resume {B_SID} hi'\""
    old_c = (
        'python3 -c \'import pty; pty.spawn(["shim", "--system-prompt-file", "/x", "--strict-mcp-config",'
        ' "--debug-file", "/d", "--model", "opus"])\' </dev/null >/dev/null 2>&1 &'
    )
    box.power_on("boot-1", f"{window_a}\n{hosted_b}\n{old_c}")
    _until(lambda: len(box.started("boot-1")) == 3, show=box.state)
    first = box.started("boot-1")
    a = next(
        r for r in first if "--model" not in r["args"] and "--resume" not in r["args"]
    )
    c = next(r for r in first if "--model" in r["args"])
    assert all(box.socket in r["tmux"] for r in first), (
        first
    )  # every one of them runs in the board's tmux
    assert (
        "--debug-file" not in c["args"][c["args"].index("--model") :]
    )  # the shim dropped the old flags
    assert c["args"].count("--system-prompt-file") == 1

    _until(
        lambda: len(_clients(box)) == 1, show=box.state
    )  # A's window is gone (C's terminal is still open)
    assert (
        len([s for s in box.sessions() if s.startswith("ti-s-t")]) == 2
    )  # closing the window only detached

    box.power_cut()
    box.power_on("boot-2", f"python3 {REVIVE} boot")
    _until(lambda: len(box.started("boot-2")) == 3, show=box.state)
    again = {r["sid"]: r for r in box.started("boot-2")}
    assert set(again) == {a["sid"], B_SID, c["sid"]}
    assert all(box.socket in r["tmux"] for r in again.values())  # all back in tmux
    assert all(
        "restarted" in r["args"][-1] for r in again.values()
    )  # each was mid-turn: the carry-on note
    names = box.sessions()
    assert f"ti-s-{B_SID[:8]}" in names
    assert len([s for s in names if s.startswith("ti-s-t")]) == 2

    # A second power cut: they ran again in boot 2, so they come back again; a second `boot` run (a re-login)
    # opens nothing more, each record was taken once.
    box.power_cut()
    box.power_on("boot-3", f"python3 {REVIVE} boot\nsleep 3\npython3 {REVIVE} boot")
    _until(lambda: len(box.started("boot-3")) == 3, show=box.state)
    time.sleep(5)
    assert {r["sid"] for r in box.started("boot-3")} == set(again)
    assert len(box.started("boot-3")) == 3


def _clients(box: Sandbox) -> list[str]:
    return [line for line in box.tmux("list-clients").stdout.splitlines() if line]
