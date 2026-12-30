#!/usr/bin/env bats
# Tests for fixes/x_output_refresh.sh with a fake xrandr, so no real screen blinks.
#
# Requires: bats (extra/bats). Run with:
#   bats linux_configuration/tests/test_x_output_refresh.bats

bats_require_minimum_version 1.5.0

setup() {
	SCRIPT="$(cd -- "$(dirname -- "$BATS_TEST_FILENAME")/.." && pwd)/fixes/x_output_refresh.sh"
	export T="$BATS_TEST_TMPDIR"
	export XOR_TRIES=6 XOR_POLL=0 XOR_SETTLE=0 XOR_I3_WAIT=0
	cat >"$T/xrandr" <<'STUB'
#!/bin/bash
[[ $1 == --query ]] || { echo "$*" >>"$T/calls"; exit 0; }
echo x >>"$T/queries"
(($(wc -l <"$T/queries") <= FAILS)) && { echo "Can't open display :0" >&2; exit 1; }
cat <<'OUT'
HDMI-1 connected 2560x1440+3840+0 (normal) 597mm x 336mm
   2560x1440     59.95 + 143.98*  120.00
DP-1 connected primary 3840x2160+0+0 (normal) 621mm x 341mm
   3840x2160     60.00 + 120.00*
OUT
STUB
	cat >"$T/i3-msg" <<'STUB'
#!/bin/bash
[[ $1 == -t ]] || { echo "$*" >>"$T/i3calls"; exit 0; }
cat "$T/workspaces" 2>/dev/null
STUB
	chmod +x "$T/xrandr" "$T/i3-msg"
	export PATH="$T:$PATH"
}

@test "X is up: every output but the skipped one goes off and back on" {
	FAILS=0 run -0 bash "$SCRIPT" DP-1
	[ "$(cat "$T/calls")" = "--output HDMI-1 --off
--output HDMI-1 --mode 2560x1440 --rate 143.98 --pos 3840x0" ]
}

@test "X refuses the first tries, as at boot: the refresh still happens" {
	FAILS=3 run -0 bash "$SCRIPT" DP-1
	grep -q -- "--output HDMI-1 --mode 2560x1440 --rate 143.98" "$T/calls"
}

@test "X never answers: it fails and touches no output" {
	FAILS=99 run -1 bash "$SCRIPT" DP-1
	[[ $output == *"not reachable after 6 tries"* ]]
	[ ! -e "$T/calls" ]
}

@test "the workspaces of the refreshed screen go back to it, focus stays where it was" {
	cat >"$T/workspaces" <<'JSON'
[{"name": "1", "output": "DP-1", "visible": true, "focused": true},
 {"name": "2", "output": "HDMI-1", "visible": true, "focused": false},
 {"name": "10: web", "output": "HDMI-1", "visible": false, "focused": false}]
JSON
	FAILS=0 run -0 bash "$SCRIPT" DP-1
	[ "$(cat "$T/i3calls")" = 'workspace --no-auto-back-and-forth "10: web"; move workspace to output HDMI-1
workspace --no-auto-back-and-forth "2"; move workspace to output HDMI-1
workspace --no-auto-back-and-forth "1"' ]
}

@test "without i3 answering it sends i3 nothing" {
	FAILS=0 run -0 bash "$SCRIPT" DP-1
	[ ! -e "$T/i3calls" ]
}
