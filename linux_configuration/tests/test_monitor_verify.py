"""Tests for linux_configuration/features/monitor_verify.py (is it shown?)."""

from __future__ import annotations

import random
import subprocess
from types import SimpleNamespace
from typing import TYPE_CHECKING

import monitor_verify
from monitor_verify import (
    DialogIo,
    aux_for,
    challenge,
    dp_link_ok,
    link_locked,
    read_dpcd,
    verify,
)
import pytest

if TYPE_CHECKING:
    from pathlib import Path

# Real DPCD 0x202..0x205 read from DP-1 (4K@120, 4 lanes) on 2026-12-19.
LOCKED = bytes([0x77, 0x77, 0x01, 0x03])


class TestLinkLocked:
    """DPCD 0x202..0x205 decoding."""

    def test_real_dp1_status_is_locked(self) -> None:
        """All four lanes CR/EQ/symbol-locked, aligned, sink in sync."""
        assert link_locked(4, LOCKED)

    def test_one_lane_not_symbol_locked(self) -> None:
        """Lane 3 missing SYMBOL_LOCKED fails the whole link."""
        assert not link_locked(4, bytes([0x77, 0x37, 0x01, 0x03]))

    def test_unused_lanes_ignored(self) -> None:
        """A 2-lane link only looks at lanes 0 and 1."""
        assert link_locked(2, bytes([0x77, 0x00, 0x01, 0x01]))

    def test_single_lane_needs_no_alignment(self) -> None:
        """Interlane alignment is meaningless with one lane."""
        assert link_locked(1, bytes([0x07, 0x00, 0x00, 0x01]))

    def test_not_aligned_or_not_in_sync(self) -> None:
        """Locked lanes still fail without alignment or receiver sync."""
        assert not link_locked(4, bytes([0x77, 0x77, 0x00, 0x03]))
        assert not link_locked(4, bytes([0x77, 0x77, 0x01, 0x00]))

    @pytest.mark.parametrize(
        ("lanes", "status"), [(0, LOCKED), (5, LOCKED), (4, b"\x77")]
    )
    def test_nonsense_input_fails(self, lanes: int, status: bytes) -> None:
        """No lanes, too many lanes or a short read is not a locked link."""
        assert not link_locked(lanes, status)


def test_aux_for_maps_name_to_dev_node(tmp_path: Path) -> None:
    """``/sys/class/drm_dp_aux_dev/drm_dp_auxN/name`` holds the output name."""
    for index, name in enumerate(["DP-1", "DP-2"]):
        (tmp_path / f"drm_dp_aux{index}").mkdir()
        (tmp_path / f"drm_dp_aux{index}" / "name").write_text(f"{name}\n")
    (tmp_path / "drm_dp_aux9").mkdir()  # no name file: skipped
    assert str(aux_for("DP-2", tmp_path)) == "/dev/drm_dp_aux1"
    assert aux_for("HDMI-1", tmp_path) is None
    assert aux_for("DP-1", tmp_path / "missing") is None


def test_read_dpcd_preads_offset(tmp_path: Path) -> None:
    """DPCD is read at an absolute offset of the AUX node."""
    node = tmp_path / "aux"
    node.write_bytes(bytes(range(256)) * 3)
    assert read_dpcd(node, 0x202, 4) == bytes([0x02, 0x03, 0x04, 0x05])


class FakeAux:
    """Serves queued (lane_count, status) answers; an exception is raised."""

    def __init__(self, *answers: tuple[int, bytes] | Exception) -> None:
        self.answers = list(answers)
        self.current: tuple[int, bytes] | Exception = (0, b"")

    def __call__(self, _aux: Path, offset: int, _count: int) -> bytes:
        if offset == monitor_verify.LANE_COUNT_SET:
            self.current = self.answers.pop(0)
        if isinstance(self.current, Exception):
            raise self.current
        lanes, status = self.current
        return (
            bytes([lanes | 0x80]) if offset == monitor_verify.LANE_COUNT_SET else status
        )


class TestDpLinkOk:
    """Polling the sink until the link locks."""

    def test_locks_after_training(self, tmp_path: Path) -> None:
        """Unlocked first, locked on the second read: True after one wait."""
        slept: list[float] = []
        fake = FakeAux((4, bytes(4)), (4, LOCKED))
        assert dp_link_ok(tmp_path, fake, slept.append) is True
        assert slept == [monitor_verify.DP_WAIT]

    def test_never_locks(self, tmp_path: Path) -> None:
        """An answering sink that never locks fails after DP_TRIES reads."""
        fake = FakeAux(*[(4, bytes(4))] * monitor_verify.DP_TRIES)
        assert dp_link_ok(tmp_path, fake, lambda _s: None) is False

    def test_flaky_aux_read_is_retried(self, tmp_path: Path) -> None:
        """nouveau's "invalid native reply" once, then a locked link."""
        fake = FakeAux(OSError("invalid native reply"), (4, LOCKED))
        assert dp_link_ok(tmp_path, fake, lambda _s: None) is True

    def test_unreadable_aux_defers(self, tmp_path: Path) -> None:
        """No permission on every try: None, so the dialog decides."""
        fake = FakeAux(*[PermissionError()] * monitor_verify.DP_TRIES)
        assert dp_link_ok(tmp_path, fake, lambda _s: None) is None


class FakeDialog:
    """``popen`` double: records argv, ``wait`` returns the clicked button."""

    def __init__(self, click: str) -> None:
        self.click = click
        self.argv: list[str] = []

    def __call__(self, argv: list[str]) -> FakeDialog:
        self.argv = argv
        return self

    def wait(self) -> int:
        """Exit status of yad: the clicked button's number, 70 on timeout."""
        text = next(a for a in self.argv if a.startswith("--text="))
        target = int(text.split("Click <b>")[1].split("<")[0])
        numbers = [int(a.split(":")[-1]) for a in self.argv if a.startswith("--button")]
        if self.click == "target":
            return target
        if self.click == "wrong":
            return next(n for n in numbers if n != target)
        return 70


def _io(dialog: FakeDialog, calls: list[list[str]], *, found: str = "123") -> DialogIo:
    def run(argv: list[str]) -> str:
        calls.append(argv)
        if argv[:2] == ["xdotool", "search"]:
            return found
        if argv[:2] == ["xdotool", "getwindowgeometry"]:
            return "WINDOW=123\nX=0\nY=0\nWIDTH=300\nHEIGHT=160\nSCREEN=0\n"
        return ""

    return DialogIo(
        run=run, popen=dialog, sleep=lambda _s: None, rng=random.SystemRandom()
    )


class TestChallenge:
    """The click-the-number dialog, only on the output under test."""

    def test_correct_click_passes_and_dialog_is_centred_on_output(self) -> None:
        """Clicking the asked number keeps the rate; the window sits on HDMI-1."""
        calls: list[list[str]] = []
        dialog = FakeDialog("target")
        assert challenge("HDMI-1", "2560x1440+3840+0", "143.98 Hz", _io(dialog, calls))
        assert ["i3-msg", "-q", "focus output HDMI-1"] in calls
        move = "[id=123] floating enable, move absolute position 4970 px 640 px"
        assert ["i3-msg", "-q", move] in calls
        assert f"--timeout={monitor_verify.CHALLENGE_SECONDS}" in dialog.argv

    @pytest.mark.parametrize("click", ["wrong", "timeout"])
    def test_wrong_click_or_timeout_fails(self, click: str) -> None:
        """A black screen (timeout) or a blind wrong guess never passes."""
        assert not challenge(
            "HDMI-1", "2560x1440+3840+0", "x", _io(FakeDialog(click), [])
        )

    def test_window_never_found_still_waits_for_answer(self) -> None:
        """If xdotool cannot find the window the answer still decides."""
        calls: list[list[str]] = []
        io = _io(FakeDialog("target"), calls, found="")
        assert challenge("HDMI-1", "2560x1440+3840+0", "x", io)
        assert not any(c[:2] == ["xdotool", "getwindowgeometry"] for c in calls)

    def test_bad_geometry_skips_the_move(self) -> None:
        """An unparsable output geometry leaves the window where i3 put it."""
        calls: list[list[str]] = []
        assert challenge("HDMI-1", "?", "x", _io(FakeDialog("target"), calls))
        assert not any("absolute" in " ".join(c) for c in calls)

    def test_failing_helpers_do_not_break_the_check(self) -> None:
        """i3-msg/xdotool errors are tolerated; the click still counts."""

        def run(argv: list[str]) -> str:
            raise subprocess.CalledProcessError(1, argv)

        io = DialogIo(run=run, popen=FakeDialog("target"), sleep=lambda _s: None)
        assert challenge("HDMI-1", "2560x1440+3840+0", "x", io)

    def test_missing_yad_fails_safe(self) -> None:
        """Without yad nothing can be confirmed, so the rate steps down."""

        def popen(_argv: list[str]) -> subprocess.Popen[str]:
            raise FileNotFoundError

        io = DialogIo(run=lambda _a: "", popen=popen, sleep=lambda _s: None)
        assert not challenge("HDMI-1", "2560x1440+3840+0", "x", io)

    def test_default_io(self, monkeypatch: pytest.MonkeyPatch) -> None:
        """With no ``io`` the real subprocess helpers are used."""
        dialog = FakeDialog("target")
        monkeypatch.setattr(
            monitor_verify.subprocess, "Popen", lambda argv, **_k: dialog(argv)
        )
        monkeypatch.setattr(
            monitor_verify.subprocess,
            "run",
            lambda *_a, **_k: SimpleNamespace(stdout=""),
        )
        monkeypatch.setattr(monitor_verify.time, "sleep", lambda _s: None)
        assert challenge("HDMI-1", "2560x1440+3840+0", "x")
        assert dialog.argv[0] == "yad"


class TestVerify:
    """DP link status first; the dialog when there is none."""

    def test_dp_answer_wins(self, tmp_path: Path) -> None:
        """A readable DP link decides without any dialog."""
        for locked in (True, False):
            answer = verify(
                "DP-2",
                "g",
                "l",
                aux=lambda _o: tmp_path,
                dp_check=lambda _n, v=locked: v,
                ask=pytest.fail,
            )
            assert answer is locked

    def test_unreadable_dp_falls_back_to_dialog(self, tmp_path: Path) -> None:
        """An AUX node that never answers defers to kuhy's click."""
        asked: list[str] = []
        assert verify(
            "DP-2", "g", "l", aux=lambda _o: tmp_path, dp_check=lambda _n: None,
            ask=lambda o, _g, _l: asked.append(o) is None,
        )  # fmt: skip
        assert asked == ["DP-2"]

    def test_hdmi_has_no_aux_and_asks(self) -> None:
        """HDMI-1 has no AUX node: the dialog decides."""
        assert not verify(
            "HDMI-1", "g", "l", aux=lambda _o: None, ask=lambda *_a: False
        )


def test_run_returns_stdout() -> None:
    """``_run`` returns a checked command's stdout."""
    assert monitor_verify._run(["printf", "ok"]) == "ok"
