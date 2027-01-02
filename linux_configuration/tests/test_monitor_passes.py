"""Tests for the dialog-pass memory in monitor_autoconfig.py.

Covers the skip, --recheck, the EDID-based key and the pass file's edge cases.
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

import monitor_autoconfig
from monitor_autoconfig import Passes, apply_once, main, watch
from monitor_layout import Mode
import pytest

from tests.test_monitor_autoconfig import (
    HDMI_SLOW,
    OFF,
    PROPS,
    FakeDisplay,
    FakeXrandr,
)

# Another monitor plugged into HDMI-0: same output, different EDID.
PROPS_OTHER = PROPS.replace("001c54", "001c55")


@pytest.fixture(autouse=True)
def isolated(monkeypatch: pytest.MonkeyPatch, tmp_path: Path) -> None:
    """Passes go to a temp runtime dir; no output has a DP AUX channel by default."""
    monkeypatch.setenv("XDG_RUNTIME_DIR", str(tmp_path))
    monkeypatch.setattr(monitor_autoconfig, "aux_for", lambda _output: None)


@pytest.fixture(autouse=True)
def checked(monkeypatch: pytest.MonkeyPatch) -> list[str]:
    """Every dialog check is recorded by its output, and passes."""
    checked: list[str] = []

    def check(output: str, _geometry: str, _label: str) -> bool:
        checked.append(output)
        return True

    monkeypatch.setattr(monitor_autoconfig, "verify", check)
    return checked


def test_edid_hex_reads_the_named_output_only() -> None:
    """Each output's EDID is its own; the next property line ends the block."""
    assert monitor_autoconfig._edid_hex(PROPS, "HDMI-0") == "00ffffffffffff001c54"
    assert monitor_autoconfig._edid_hex(PROPS, "DP-0") == "00ffffffffffff0010ac"
    assert monitor_autoconfig._edid_hex(PROPS, "DP-9") == ""


def test_remembered_key_names_output_edid_size_and_rate() -> None:
    """The key is output, EDID hash, size and rate, in that order."""
    digest = hashlib.sha256(b"00ffffffffffff001c54").hexdigest()
    key = monitor_autoconfig._remembered_key(
        FakeXrandr(), "HDMI-0", Mode(2560, 1440, "143.98")
    )
    assert key == f"HDMI-0 {digest} 2560x1440 143.98"


HDMI_SKIP_LOG = "skipped check: HDMI-0 2560x1440@143.98"


def test_passed_dialog_check_is_skipped_when_the_monitor_returns(
    tmp_path: Path, checked: list[str], capsys: pytest.CaptureFixture[str]
) -> None:
    """The same monitor back on a mode that passed is not asked again; logged."""
    path = tmp_path / monitor_autoconfig.PASSES_FILE
    for _ in range(2):
        apply_once(
            "DP-0",
            run=FakeXrandr(HDMI_SLOW),
            settle=lambda: None,
            passes=Passes(path),
        )
    assert checked == ["HDMI-0"]
    assert HDMI_SKIP_LOG in capsys.readouterr().out


def test_watch_keeps_passes_across_hotplugs(checked: list[str]) -> None:
    """A pass lasts the watcher's life: the hotplug back on that mode is skipped."""
    with pytest.raises(ConnectionError):
        watch(
            "DP-0",
            display=FakeDisplay([2]),
            run=FakeXrandr(HDMI_SLOW, HDMI_SLOW),
            settle=lambda: None,
            passes=Passes(None),
        )
    assert checked == ["HDMI-0"]


def test_recheck_asks_again_and_a_failure_forgets_the_pass(
    tmp_path: Path, checked: list[str]
) -> None:
    """``--recheck`` asks at once; a mode that now fails is no longer remembered."""
    path = tmp_path / monitor_autoconfig.PASSES_FILE
    apply_once(
        "DP-0", run=FakeXrandr(HDMI_SLOW), settle=lambda: None, passes=Passes(path)
    )
    asked: list[str] = []

    def refuse(output: str, _geometry: str, _label: str) -> bool:
        asked.append(output)
        return False

    caps: dict[str, float] = {}
    apply_once(
        "DP-0",
        run=FakeXrandr(HDMI_SLOW, HDMI_SLOW, HDMI_SLOW),
        settle=lambda: None,
        caps=caps,
        check=refuse,
        passes=Passes(path, recheck=True),
    )
    assert asked == ["HDMI-0", "HDMI-0"]
    assert caps == {"HDMI-0": 59.95}
    assert json.loads(path.read_text()) == []
    apply_once(
        "DP-0", run=FakeXrandr(HDMI_SLOW), settle=lambda: None, passes=Passes(path)
    )
    assert checked == ["HDMI-0", "HDMI-0"]


def test_displayport_output_is_checked_every_time(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, checked: list[str]
) -> None:
    """A DP output with an AUX channel is verified over DPCD each time, not skipped."""
    monkeypatch.setattr(
        monitor_autoconfig,
        "aux_for",
        lambda name: Path("/dev/drm_dp_aux0") if name == "DP-0" else None,
    )
    path = tmp_path / monitor_autoconfig.PASSES_FILE
    for _ in range(2):
        apply_once(
            "DP-0", run=FakeXrandr(OFF), settle=lambda: None, passes=Passes(path)
        )
    assert checked == ["DP-0", "DP-0"]
    assert not path.exists()


def test_monitor_without_edid_is_asked_every_time(
    tmp_path: Path, checked: list[str]
) -> None:
    """Without an EDID a monitor cannot be told apart, so nothing is remembered."""
    path = tmp_path / monitor_autoconfig.PASSES_FILE
    for _ in range(2):
        apply_once(
            "DP-0",
            run=FakeXrandr(HDMI_SLOW, props=""),
            settle=lambda: None,
            passes=Passes(path),
        )
    assert checked == ["HDMI-0", "HDMI-0"]
    assert not path.exists()


def test_failed_edid_query_is_asked_not_skipped(
    tmp_path: Path, checked: list[str]
) -> None:
    """If xrandr cannot report the EDID, the check is asked, as before."""
    apply_once(
        "DP-0",
        run=FakeXrandr(HDMI_SLOW, props=None),
        settle=lambda: None,
        passes=Passes(tmp_path / monitor_autoconfig.PASSES_FILE),
    )
    assert checked == ["HDMI-0"]


def test_different_monitor_on_the_same_output_is_asked(
    tmp_path: Path, checked: list[str]
) -> None:
    """Another EDID on the same output is another monitor: asked again."""
    path = tmp_path / monitor_autoconfig.PASSES_FILE
    apply_once(
        "DP-0", run=FakeXrandr(HDMI_SLOW), settle=lambda: None, passes=Passes(path)
    )
    apply_once(
        "DP-0",
        run=FakeXrandr(HDMI_SLOW, props=PROPS_OTHER),
        settle=lambda: None,
        passes=Passes(path),
    )
    assert checked == ["HDMI-0", "HDMI-0"]


def test_passes_file_problems_never_stop_the_watcher(
    tmp_path: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    """Missing, corrupt or unwritable pass files are harmless."""
    assert not Passes(tmp_path / "absent.json").known("key")
    corrupt = tmp_path / "corrupt.json"
    corrupt.write_text("{not json")
    assert not Passes(corrupt).known("key")
    number = tmp_path / "number.json"
    number.write_text("5")
    assert not Passes(number).known("key")
    unwritable = Passes(tmp_path / "no-dir" / "passes.json")
    unwritable.record("key", passed=True)
    assert unwritable.known("key")
    assert "cannot save passes" in capsys.readouterr().err


def test_passes_live_in_the_runtime_dir(monkeypatch: pytest.MonkeyPatch) -> None:
    """The file sits in ``$XDG_RUNTIME_DIR`` (tmpfs); without it, memory only."""
    monkeypatch.setenv("XDG_RUNTIME_DIR", "/run/user/1000")
    assert monitor_autoconfig._passes_path() == Path(
        "/run/user/1000", monitor_autoconfig.PASSES_FILE
    )
    monkeypatch.delenv("XDG_RUNTIME_DIR")
    assert monitor_autoconfig._passes_path() is None


@pytest.mark.parametrize(("flags", "recheck"), [([], False), (["--recheck"], True)])
def test_main_recheck_flag_reaches_the_passes(
    monkeypatch: pytest.MonkeyPatch, *, flags: list[str], recheck: bool
) -> None:
    """``--recheck`` hands ``apply_once`` passes that ask every check again."""
    seen: list[Passes | None] = []

    def fake_apply(*_args: object, passes: Passes | None, **_kwargs: object) -> bool:
        seen.append(passes)
        return False

    monkeypatch.setattr(monitor_autoconfig, "apply_once", fake_apply)
    assert main(["--once", *flags], run=FakeXrandr()) == 0
    (passes,) = seen
    assert passes is not None
    assert passes.recheck is recheck
