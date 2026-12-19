"""Tests for linux_configuration/features/monitor_layout.py (xrandr planner)."""

from __future__ import annotations

import io

import monitor_layout
from monitor_layout import Mode, fallback, parse_xrandr, pick_mode, plan
import pytest

AXES = "(normal left inverted right x axis y axis)"

# Real `xrandr --query` from 2026-11-11: DP-0 connected but switched off, the
# state that made kuhy's manual `xrandr --size` attempt fail.
DP0_OFF = f"""\
Screen 0: minimum 8 x 8, current 6400 x 1440, maximum 32767 x 32767
HDMI-0 connected 2560x1440+3840+0 {AXES} 698mm x 393mm
   2560x1440     59.95 + 143.98*  120.00
   3840x2160     59.94    50.00
   1920x1080    120.00   119.88   100.00    60.00    59.94    50.00
DP-0 connected primary {AXES}
   3840x2160     60.00 + 144.00   119.88   100.00    59.94    50.00
   2560x1440    144.00   120.00
   1920x1080    119.88    60.00    59.94    50.00
DP-1 disconnected {AXES}
DP-3 disconnected {AXES}
"""

# The same machine after the fix: both outputs at native size, max refresh.
BOTH_BEST = f"""\
Screen 0: minimum 8 x 8, current 6400 x 2160, maximum 32767 x 32767
HDMI-0 connected 2560x1440+3840+0 {AXES} 698mm x 393mm
   2560x1440     59.95 + 143.98*  120.00
   3840x2160     59.94    50.00
DP-0 connected primary 3840x2160+0+0 {AXES} 620mm x 340mm
   3840x2160     60.00 + 144.00*  119.88
DP-1 disconnected {AXES}
"""

# DP-0 unplugged while still holding a CRTC; HDMI-0 sits at +3840.
DP0_UNPLUGGED = f"""\
Screen 0: minimum 8 x 8, current 6400 x 2160, maximum 32767 x 32767
HDMI-0 connected 2560x1440+3840+0 {AXES} 698mm x 393mm
   2560x1440     59.95 + 143.98*  120.00
DP-0 disconnected primary 3840x2160+0+0 {AXES} 0mm x 0mm
"""

# A monitor whose EDID marks no preferred mode, with an interlaced mode too.
NO_PREFERRED = f"""\
Screen 0: minimum 8 x 8, current 3840 x 2160, maximum 32767 x 32767
DP-0 connected primary 3840x2160+0+0 {AXES} 620mm x 340mm
   3840x2160     60.00*+
DP-1 connected {AXES}
   1920x1080     60.00    75.00
   1920x1080i    120.00
   1280x1024     85.00
"""

# Real `xrandr --query` from 2026-11-12: DP-2 (4K) connected but off. The
# bigger monitor must become primary and leftmost without naming it.
DP2_OFF = f"""\
Screen 0: minimum 8 x 8, current 6400 x 1440, maximum 32767 x 32767
HDMI-0 connected primary 2560x1440+3840+0 {AXES} 600mm x 330mm
   2560x1440     59.95 + 143.98*  120.00
   3840x2160     59.94    50.00
DP-1 disconnected {AXES}
DP-2 connected {AXES}
   3840x2160     60.00 + 144.00   119.88   100.00
   2560x1440    144.00   120.00
"""

HDMI_BEST = ["--output", "HDMI-0", "--mode", "2560x1440", "--rate", "143.98"]


class TestParse:
    """``parse_xrandr`` reads connection, primary, geometry and modes."""

    def test_connection_primary_and_geometry(self) -> None:
        """Off outputs have no geometry; on outputs report size and position."""
        outputs = {o.name: o for o in parse_xrandr(DP0_OFF)}
        assert outputs["DP-0"].connected
        assert outputs["DP-0"].primary
        assert outputs["DP-0"].geometry is None
        assert outputs["HDMI-0"].geometry == "2560x1440+3840+0"
        assert not outputs["DP-1"].connected

    def test_flags_separated_by_space(self) -> None:
        """``59.95 +`` marks 59.95 preferred; ``143.98*`` marks it current."""
        hdmi = next(o for o in parse_xrandr(DP0_OFF) if o.name == "HDMI-0")
        assert hdmi.preferred_size == (2560, 1440)
        assert hdmi.current == Mode(2560, 1440, "143.98")

    def test_combined_flags(self) -> None:
        """``60.00*+`` is both current and preferred."""
        dp0 = parse_xrandr(NO_PREFERRED)[0]
        assert dp0.current == Mode(3840, 2160, "60.00")
        assert dp0.preferred_size == (3840, 2160)


class TestPickMode:
    """Best mode = native (preferred) size at its highest refresh rate."""

    def test_native_size_beats_bigger_listed_size(self) -> None:
        """HDMI-0 lists 3840x2160@60 but its native 1440p@144 wins."""
        hdmi = next(o for o in parse_xrandr(DP0_OFF) if o.name == "HDMI-0")
        assert pick_mode(hdmi) == Mode(2560, 1440, "143.98")

    def test_highest_rate_at_preferred_size(self) -> None:
        """DP-0's preferred is 4K@60; 144 Hz at the same size is picked."""
        dp0 = next(o for o in parse_xrandr(DP0_OFF) if o.name == "DP-0")
        assert pick_mode(dp0) == Mode(3840, 2160, "144.00")

    def test_no_preferred_falls_back_to_largest_progressive(self) -> None:
        """Without ``+``: largest area, then fastest; interlaced skipped."""
        dp1 = parse_xrandr(NO_PREFERRED)[1]
        assert pick_mode(dp1) == Mode(1920, 1080, "75.00")


class TestPlan:
    """``plan`` returns xrandr args, or ``[]`` when nothing needs changing."""

    def test_turns_on_off_output_left_of_others(self) -> None:
        """The failing 2026-11-11 state: DP-0 on at 0x0, HDMI-0 to its right."""
        assert plan(parse_xrandr(DP0_OFF), "DP-0") == [
            "--output", "DP-0", "--mode", "3840x2160", "--rate", "144.00",
            "--pos", "0x0", "--primary",
            *HDMI_BEST, "--pos", "3840x0",
        ]  # fmt: skip

    def test_already_best_is_noop(self) -> None:
        """No xrandr call when every output already runs its best mode."""
        assert plan(parse_xrandr(BOTH_BEST), "DP-0") == []

    def test_unplugged_primary_is_turned_off_and_gap_closed(self) -> None:
        """HDMI-0 slides to 0x0 and becomes primary; DP-0 releases its CRTC."""
        assert plan(parse_xrandr(DP0_UNPLUGGED), "DP-0") == [
            *HDMI_BEST, "--pos", "0x0", "--primary",
            "--output", "DP-0", "--off",
        ]  # fmt: skip

    def test_unknown_primary_uses_biggest(self) -> None:
        """A named primary that is not connected falls back to the biggest."""
        args = plan(parse_xrandr(DP2_OFF), "DP-9")
        assert args[:10] == plan(parse_xrandr(DP2_OFF))[:10]
        assert args[1] == "DP-2"

    def test_no_primary_named_picks_biggest_native_leftmost(self) -> None:
        """``primary=None``: the largest native mode (DP-2 4K) leads the row."""
        assert plan(parse_xrandr(DP2_OFF), None) == [
            "--output", "DP-2", "--mode", "3840x2160", "--rate", "144.00",
            "--pos", "0x0", "--primary",
            *HDMI_BEST, "--pos", "3840x0",
        ]  # fmt: skip

    def test_nothing_connected_is_noop(self) -> None:
        """No connected output means no xrandr call at all."""
        assert plan(parse_xrandr("Screen 0: minimum 8 x 8\n"), "DP-0") == []


class TestMaxRate:
    """A per-output cap keeps a monitor off rates its link cannot carry."""

    def test_cap_picks_fastest_rate_under_it(self) -> None:
        """HDMI-0 capped at 60 Hz runs native 1440p at 59.95, not 143.98."""
        hdmi = next(o for o in parse_xrandr(DP0_OFF) if o.name == "HDMI-0")
        assert pick_mode(hdmi, 60.0) == Mode(2560, 1440, "59.95")

    def test_cap_too_low_for_native_falls_back_to_any_size(self) -> None:
        """No native mode under the cap: the largest allowed mode is used."""
        hdmi = next(o for o in parse_xrandr(DP0_OFF) if o.name == "HDMI-0")
        assert pick_mode(hdmi, 50.0) == Mode(3840, 2160, "50.00")

    def test_plan_caps_only_the_named_output(self) -> None:
        """2026-12-19: HDMI black at 143.98 Hz; the cap brings 59.95 back."""
        assert plan(parse_xrandr(BOTH_BEST), "DP-0", {"HDMI-0": 60.0}) == [
            "--output", "DP-0", "--mode", "3840x2160", "--rate", "144.00",
            "--pos", "0x0", "--primary",
            "--output", "HDMI-0", "--mode", "2560x1440", "--rate", "59.95",
            "--pos", "3840x0",
        ]  # fmt: skip


class TestFallback:
    """``fallback`` = next slower rate at the same size, never below the floor."""

    def test_steps_down_to_next_rate(self) -> None:
        """HDMI-0 at 143.98 falls back to 120, then to the 59.95 floor."""
        hdmi = next(o for o in parse_xrandr(DP0_OFF) if o.name == "HDMI-0")
        assert fallback(hdmi, Mode(2560, 1440, "143.98")) == Mode(2560, 1440, "120.00")
        assert fallback(hdmi, Mode(2560, 1440, "120.00")) == Mode(2560, 1440, "59.95")

    def test_preferred_rate_is_the_floor(self) -> None:
        """At the EDID-preferred 59.95 there is nothing safer to try."""
        hdmi = next(o for o in parse_xrandr(DP0_OFF) if o.name == "HDMI-0")
        assert fallback(hdmi, Mode(2560, 1440, "59.95")) is None

    def test_other_size_floors_at_slowest(self) -> None:
        """Without a preferred rate at that size the slowest listed is the floor."""
        hdmi = next(o for o in parse_xrandr(DP0_OFF) if o.name == "HDMI-0")
        assert fallback(hdmi, Mode(1920, 1080, "60.00")) == Mode(1920, 1080, "59.94")
        assert fallback(hdmi, Mode(1920, 1080, "50.00")) is None

    def test_unlisted_mode_has_no_fallback(self) -> None:
        """A mode the output does not list is its own floor."""
        hdmi = next(o for o in parse_xrandr(DP0_OFF) if o.name == "HDMI-0")
        assert fallback(hdmi, Mode(800, 600, "60.00")) is None


def test_main_prints_plan_for_stdin(
    monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    """``xrandr | monitor_layout.py`` prints the plan without touching X."""
    monkeypatch.setattr(monitor_layout.sys, "stdin", io.StringIO(DP0_OFF))
    assert monitor_layout.main() == 0
    assert capsys.readouterr().out.split()[:3] == ["--output", "DP-0", "--mode"]
