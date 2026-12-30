#!/bin/bash
# Re-set every active X output except the one given (off, then the same mode, rate, position,
# primary flag). Run by nouveau-edid-pin a few seconds after a DisplayPort monitor is plugged in:
# on 2026-12-06 a DP replug left the HDMI screen mirroring the 4K at the wrong size while X,
# i3 and the kernel all reported the right layout; only an off/on of HDMI fixed it.
# (Claude for kuhy, 2026-12-06)  Usage: x-output-refresh <output-to-skip>
# Source: testsAndMisc linux_configuration/fixes/x_output_refresh.sh (MIT, see the repo LICENSE),
# installed as /usr/local/bin/x-output-refresh: sudo install -m755 x_output_refresh.sh /usr/local/bin/x-output-refresh
# No -e on purpose: one output's failed xrandr call must not leave the remaining outputs untouched.
set -uo pipefail
skip="${1:-}"
export DISPLAY="${DISPLAY:-:0}"

# At boot this can start before X takes the user's login ("Can't open display :0" on 2026-12-30,
# the refresh was lost): wait for X, then let the session's own layout script finish first.
tries="${XOR_TRIES:-60}"
waited=0
until xrandr --query >/dev/null 2>&1; do
	((++waited >= tries)) && echo "x-output-refresh: X on $DISPLAY not reachable after $tries tries" >&2 && exit 1
	sleep "${XOR_POLL:-1}"
done
((waited)) && sleep "${XOR_SETTLE:-5}"

# i3 moves the workspaces of a screen that goes off to another one and leaves them there.
workspaces() { i3-msg -t get_workspaces 2>/dev/null | jq -r "$1" 2>/dev/null; }
goto() { i3-msg "workspace --no-auto-back-and-forth \"$1\"$2" >/dev/null; }
# $1 = output, $2 = its workspaces before, the shown one last, $3 = the focused one before
put_back() {
	local ws
	[[ -n $2 ]] || return 0
	while read -r ws; do goto "$ws" "; move workspace to output $1"; done <<<"$2"
	[[ -z $3 ]] || goto "$3" ""
}

# name mode rate x y primary(0/1) for each active output
xrandr --query | awk '
	/ connected/ {
		name=$1; geo=""; prim=0
		for (i=3; i<=NF; i++) { if ($i=="primary") prim=1; if ($i ~ /^[0-9]+x[0-9]+\+[0-9]+\+[0-9]+$/) { geo=$i; break } }
		next_is_mode=(geo!=""); next
	}
	/^[^ ]/ { next_is_mode=0; next }
	next_is_mode && /\*/ {
		mode=$1
		for (i=2; i<=NF; i++) if ($i ~ /\*/) { rate=$i; gsub(/[*+]/, "", rate) }
		split(geo, a, "+")
		print name, mode, rate, a[2], a[3], prim
		next_is_mode=0
	}' | while read -r name mode rate x y prim; do
	[[ $name == "$skip" ]] && continue
	args=(--output "$name" --mode "$mode" --rate "$rate" --pos "${x}x${y}")
	((prim)) && args+=(--primary)
	echo "x-output-refresh: $name off/on as $mode@$rate +$x+$y"
	theirs=$(workspaces "map(select(.output == \"$name\")) | sort_by(.visible)[].name")
	focused=$(workspaces '.[] | select(.focused).name')
	xrandr --output "$name" --off
	sleep 1
	xrandr "${args[@]}"
	sleep "${XOR_I3_WAIT:-1}" # i3 has to see the screen again first
	put_back "$name" "$theirs" "$focused"
done
