"""Tests for linux_configuration/features/monitor_autoconfig.py (I/O shell)."""

from __future__ import annotations

from pathlib import Path
import subprocess
from types import SimpleNamespace
from typing import TYPE_CHECKING

import monitor_autoconfig
from monitor_autoconfig import Passes, apply_once, main, watch
import pytest

if TYPE_CHECKING:
    from collections.abc import Callable

OFF = """\
DP-0 connected primary (normal left inverted right x axis y axis)
   3840x2160     60.00 + 144.00
HDMI-0 connected 2560x1440+3840+0 (normal left inverted right x axis y axis)
   2560x1440     59.95 + 143.98*
"""
BEST = """\
DP-0 connected primary 3840x2160+0+0 (normal left inverted right x axis y axis)
   3840x2160     60.00 + 144.00*
HDMI-0 connected 2560x1440+3840+0 (normal left inverted right x axis y axis)
   2560x1440     59.95 + 143.98*
"""
WANT = [
    "xrandr", "--output", "DP-0", "--mode", "3840x2160", "--rate", "144.00",
    "--pos", "0x0", "--primary", "--output", "HDMI-0", "--mode", "2560x1440",
    "--rate", "143.98", "--pos", "3840x0",
]  # fmt: skip


NO_MODES_YET = """\
DP-0 connected primary (normal left inverted right x axis y axis)
HDMI-0 connected 2560x1440+3840+0 (normal left inverted right x axis y axis)
   2560x1440     59.95 + 143.98*
"""


# ``xrandr --prop``: an output's EDID is its "\tEDID:" line, then "\t\t" hex rows.
PROPS = (
    "Screen 0: minimum 320 x 200, current 6400 x 2160, maximum 16384 x 16384\n"
    "DP-0 connected primary 3840x2160+0+0 (normal) 597mm x 336mm\n"
    "\tEDID:\n"
    "\t\t00ffffffffffff0010ac\n"
    "\tlink-status: Good\n"
    "\t\tsupported: Good, Bad\n"
    "HDMI-0 connected 2560x1440+3840+0 (normal) 597mm x 336mm\n"
    "\tEDID:\n"
    "\t\t00ffffffffffff001c54\n"
    "\tnon-desktop: 0\n"
)


@pytest.fixture(autouse=True)
def isolated(monkeypatch: pytest.MonkeyPatch, tmp_path: Path) -> None:
    """Passes go to a temp runtime dir; no output has a DP AUX channel by default."""
    monkeypatch.setenv("XDG_RUNTIME_DIR", str(tmp_path))
    monkeypatch.setattr(monitor_autoconfig, "aux_for", lambda _output: None)


@pytest.fixture(autouse=True)
def checked(monkeypatch: pytest.MonkeyPatch) -> list[str]:
    """Never open a real dialog: the default check passes and records outputs."""
    checked: list[str] = []

    def check(output: str, _geometry: str, _label: str) -> bool:
        checked.append(output)
        return True

    monkeypatch.setattr(monitor_autoconfig, "verify", check)
    return checked


class FakeXrandr:
    """Serves queued ``xrandr --query`` texts and records apply calls."""

    def __init__(
        self, *queries: str, fail_apply: bool = False, props: str | None = PROPS
    ) -> None:
        self.queries = list(queries)
        self.applied: list[list[str]] = []
        self.fail_apply = fail_apply
        self.props = props

    def __call__(self, argv: list[str]) -> str:
        if argv == ["xrandr", "--query"]:
            return self.queries.pop(0)
        if argv == ["xrandr", "--prop"]:
            if self.props is None:
                raise subprocess.CalledProcessError(1, argv, stderr="no props")
            return self.props
        self.applied.append(argv)
        if self.fail_apply:
            raise subprocess.CalledProcessError(1, argv, stderr="crtc failed")
        return ""


class FakeDisplay:
    """Xlib display double: ``events`` batches, then the X server goes away."""

    def __init__(self, batches: list[int]) -> None:
        self.batches = batches
        self.pending = 0
        self.selected: list[int] = []
        self.handshakes = 0
        root = type("Root", (), {"xrandr_select_input": self.selected.append})()
        self.screen: Callable[[], object] = type("S", (), {"root": root})

    def next_event(self) -> None:
        if self.pending:
            self.pending -= 1
            return
        if not self.batches:
            raise ConnectionError
        self.pending = self.batches.pop(0) - 1

    def pending_events(self) -> int:
        return self.pending

    def xrandr_query_version(self) -> None:
        """X only sends RandR 1.2+ output events after this handshake."""
        self.handshakes += 1


def test_apply_once_runs_planned_xrandr() -> None:
    """An off monitor gets switched on with one xrandr call."""
    fake = FakeXrandr(OFF)
    assert apply_once("DP-0", run=fake) is True
    assert fake.applied == [WANT]


HDMI_AT = """\
DP-0 connected primary 3840x2160+0+0 (normal left inverted right x axis y axis)
   3840x2160     60.00 + 144.00*
HDMI-0 connected 2560x1440+3840+0 (normal left inverted right x axis y axis)
   2560x1440     59.95 + 143.98{a}  120.00{b}
"""
HDMI_SLOW = HDMI_AT.format(a="", b="").replace("59.95 +", "59.95*+")


def test_apply_once_verifies_only_changed_fast_outputs(checked: list[str]) -> None:
    """DP-0 newly at 144 is verified; HDMI-0 already at its mode is not."""
    apply_once("DP-0", run=FakeXrandr(OFF))
    assert checked == ["DP-0"]


def test_apply_once_steps_down_until_shown() -> None:
    """143.98 not seen, 120 not seen: HDMI-0 ends at the 59.95 floor, unchecked."""
    fake = FakeXrandr(
        HDMI_SLOW, HDMI_AT.format(a="*", b=""), HDMI_AT.format(a="", b="*")
    )
    asked: list[tuple[str, str, str]] = []

    def check(output: str, geometry: str, label: str) -> bool:
        asked.append((output, geometry, label))
        return False

    caps: dict[str, float] = {}
    assert apply_once("DP-0", run=fake, settle=lambda: None, caps=caps, check=check)
    rates = [argv[argv.index("HDMI-0") + 4] for argv in fake.applied]
    assert rates == ["143.98", "120.00", "59.95"]
    assert asked == [
        ("HDMI-0", "2560x1440+3840+0", "143.98 Hz"),
        ("HDMI-0", "2560x1440+3840+0", "120.00 Hz"),
    ]
    assert caps == {"HDMI-0": 59.95}
    assert fake.queries == []


def test_apply_once_keeps_rate_that_is_shown() -> None:
    """A passed check leaves the fast rate and no cap behind."""
    fake = FakeXrandr(HDMI_SLOW)
    caps: dict[str, float] = {}
    apply_once("DP-0", run=fake, caps=caps, check=lambda *_a: True)
    assert len(fake.applied) == 1
    assert caps == {}


def test_apply_once_noop_when_best() -> None:
    """Already-best layout means no xrandr call (no flicker on stray events)."""
    fake = FakeXrandr(BEST)
    assert apply_once("DP-0", run=fake) is False
    assert fake.applied == []


def test_watch_applies_at_start_and_once_per_burst() -> None:
    """A burst of 3 hotplug events is drained and handled by one apply."""
    fake = FakeXrandr(OFF, BEST)
    display = FakeDisplay([3])
    with pytest.raises(ConnectionError):
        watch("DP-0", display=display, run=fake, settle=lambda: None)
    assert display.handshakes == 1
    assert display.selected == [monitor_autoconfig.OUTPUT_CHANGE_MASK]
    assert fake.applied == [WANT]
    assert fake.queries == []


def test_main_dry_run_prints_command(capsys: pytest.CaptureFixture[str]) -> None:
    """``--dry-run`` prints the xrandr command and changes nothing."""
    fake = FakeXrandr(OFF)
    assert main(["--dry-run"], run=fake) == 0
    assert capsys.readouterr().out.split() == WANT
    assert fake.applied == []


def test_main_once_applies(monkeypatch: pytest.MonkeyPatch) -> None:
    """``--once`` applies the layout and exits without watching."""
    fake = FakeXrandr(OFF)
    monkeypatch.setattr(monitor_autoconfig, "watch", pytest.fail)
    assert main(["--once", "--primary", "DP-0"], run=fake) == 0
    assert fake.applied == [WANT]


def test_main_default_watches(monkeypatch: pytest.MonkeyPatch) -> None:
    """With no mode flag, ``main`` hands off to ``watch`` with the caps."""
    seen: list[tuple[str | None, dict[str, float] | None]] = []

    def fake_watch(
        primary: str | None, caps: dict[str, float] | None, passes: Passes | None
    ) -> None:
        assert passes is not None
        seen.append((primary, caps))

    monkeypatch.setattr(monitor_autoconfig, "watch", fake_watch)
    assert main([]) == 0
    assert main(["--max-rate", "HDMI-1=60"]) == 0
    assert seen == [(None, {}), (None, {"HDMI-1": 60.0})]


def test_main_max_rate_caps_applied_rate() -> None:
    """``--max-rate HDMI-0=60`` puts HDMI-0 at 59.95, everything else unchanged."""
    fake = FakeXrandr(OFF)
    assert main(["--once", "--primary", "DP-0", "--max-rate", "HDMI-0=60"], fake) == 0
    assert fake.applied == [[*WANT[:-3], "59.95", *WANT[-2:]]]


@pytest.mark.parametrize("bad", ["HDMI-1", "=60", "HDMI-1=fast", "HDMI-1=0"])
def test_main_rejects_malformed_max_rate(bad: str) -> None:
    """A cap that is not ``OUTPUT=HZ`` with HZ > 0 is a usage error."""
    with pytest.raises(SystemExit):
        main(["--dry-run", "--max-rate", bad], run=FakeXrandr(OFF))


def test_apply_once_waits_for_late_edid_modes() -> None:
    """A just-plugged monitor with no modes yet is re-queried, then applied."""
    fake = FakeXrandr(NO_MODES_YET, OFF)
    settles: list[None] = []
    assert apply_once("DP-0", run=fake, settle=lambda: settles.append(None))
    assert settles == [None]
    assert fake.applied == [WANT]


def test_apply_once_gives_up_waiting_after_tries() -> None:
    """Modes that never appear stop the retry; the rest is still laid out."""
    fake = FakeXrandr(NO_MODES_YET, NO_MODES_YET)
    assert apply_once("DP-0", run=fake, settle=lambda: None, tries=2) is True
    assert fake.applied[0][:3] == ["xrandr", "--output", "HDMI-0"]


def test_watch_survives_failed_xrandr(capsys: pytest.CaptureFixture[str]) -> None:
    """A failing apply is logged and the watcher keeps handling events."""
    fake = FakeXrandr(OFF, OFF, fail_apply=True)
    with pytest.raises(ConnectionError):
        watch("DP-0", display=FakeDisplay([1]), run=fake, settle=lambda: None)
    assert fake.applied == [WANT, WANT]
    assert "crtc failed" in capsys.readouterr().err


def test_run_returns_stdout(monkeypatch: pytest.MonkeyPatch) -> None:
    """``_run`` is a checked subprocess call returning stdout."""
    calls: list[tuple[list[str], dict[str, object]]] = []

    def fake_run(argv: list[str], **kwargs: object) -> SimpleNamespace:
        calls.append((argv, kwargs))
        return SimpleNamespace(stdout="out")

    monkeypatch.setattr(monitor_autoconfig.subprocess, "run", fake_run)
    assert monitor_autoconfig._run(["xrandr"]) == "out"
    assert calls[0][1]["check"] is True


def test_settle_sleeps_settle_seconds(monkeypatch: pytest.MonkeyPatch) -> None:
    """The real settle waits ``SETTLE_SECONDS`` for EDID to arrive."""
    slept: list[float] = []
    monkeypatch.setattr(monitor_autoconfig.time, "sleep", slept.append)
    monitor_autoconfig._settle()
    assert slept == [monitor_autoconfig.SETTLE_SECONDS]


class _RefusedError(Exception):
    """Stands in for ``Xlib.error.DisplayConnectionError``."""


def test_open_display_waits_for_login(monkeypatch: pytest.MonkeyPatch) -> None:
    """At the greeter X refuses us; keep retrying until the login's auth works."""
    sentinel = object()
    answers: list[object] = [_RefusedError(), _RefusedError(), sentinel]

    def display() -> object:
        answer = answers.pop(0)
        if isinstance(answer, Exception):
            raise answer
        return answer

    modules = {
        "Xlib.display": SimpleNamespace(Display=display),
        "Xlib.error": SimpleNamespace(DisplayConnectionError=_RefusedError),
    }
    monkeypatch.setattr(monitor_autoconfig.importlib, "import_module", modules.get)
    slept: list[float] = []
    assert monitor_autoconfig._open_display(sleep=slept.append) is sentinel
    assert slept == [monitor_autoconfig.CONNECT_WAIT] * 2


def test_unit_passes_xauthority() -> None:
    """The unit must find the login's X cookie even before i3 exports it."""
    unit = (
        Path(monitor_autoconfig.__file__).parent / "systemd/monitor-autoconfig.service"
    )
    assert "Environment=XAUTHORITY=%h/.Xauthority" in unit.read_text()
