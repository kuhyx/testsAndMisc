#!/bin/bash
# hdmi_refresh_probe.sh — find the fastest refresh rate HDMI-1 (the G27Q,
# 2560x1440) really shows, the way games confirm a mode change.
#
# Each rate, fastest first, gets ROUNDS rounds; every round drops to 59.95 Hz,
# switches back (a fresh link retrain: the 2026-12-19 black screen was a link
# that did not come up) and shows a dialog ONLY on HDMI-1: "click 7" among 4
# shuffled numbers, 10 s to answer. A timeout or a wrong button = not visible,
# so a black screen can never pass. The first rate passing every round stays
# on and is written to /tmp/hdmi_rate_game_probe.result; nothing passing
# leaves 59.95 Hz. Make a winner below 143.98 permanent with
# --max-rate HDMI-1=<Hz> in features/systemd/monitor-autoconfig.service.
#
# Usage: hdmi_refresh_probe.sh   (as kuhy, in the running X session)
set -euo pipefail

OUT=HDMI-1
SAFE=59.95
ANSWER_S=10
ROUNDS=3
TITLE="HDMI refresh test"
RESULT=/tmp/hdmi_rate_game_probe.result
LOG=/tmp/hdmi_rate_game_probe.log
# label | mode name | modeline for a custom mode (empty = EDID mode)
CANDIDATES=(
	"143.98|2560x1440|"
	"120.00|2560x1440|"
	"100|2560x1440_100|402.82 2560 2608 2640 2720 1440 1443 1448 1481 +hsync -vsync"
	"84|2560x1440_84|338.38 2560 2608 2640 2720 1440 1443 1448 1481 +hsync -vsync"
	"75|2560x1440_75|302.12 2560 2608 2640 2720 1440 1443 1448 1481 +hsync -vsync"
)

log() { printf '%s %s\n' "$(date +%T)" "$*" | tee -a "$LOG"; }
safe() { xrandr --output "$OUT" --mode 2560x1440 --rate "$SAFE"; }

set_rate() { # label mode modeline
	if [[ -n "$3" ]]; then
		# shellcheck disable=SC2086 # the modeline is a word list on purpose
		xrandr --newmode "$2" $3 2>/dev/null || true
		xrandr --addmode "$OUT" "$2" 2>/dev/null || true
		xrandr --output "$OUT" --mode "$2"
	else
		xrandr --output "$OUT" --mode "$2" --rate "$1"
	fi
}

hdmi_geometry() { # -> "W H X Y" of HDMI-1
	xrandr | sed -nE "s/^$OUT connected (primary )?([0-9]+)x([0-9]+)\+([0-9]+)\+([0-9]+).*/\2 \3 \4 \5/p"
}

challenge() { # text timeout -> 0 only if the target button was clicked
	local text=$1 timeout=$2 nums target btns=() n pid wid rc
	mapfile -t nums < <(shuf -i 1-9 -n 4)
	target=${nums[RANDOM % 4]}
	for n in "${nums[@]}"; do btns+=("--button=  $n  :$n"); done
	read -r W H X Y <<<"$(hdmi_geometry)"
	i3-msg -q "focus output $OUT" || true
	local title="$TITLE #$RANDOM$RANDOM"
	yad --title="$title" --text-align=center --borders=20 --fixed \
		--text="<span size='x-large'>$text\n\nClick <b>$target</b> within ${timeout}s</span>" \
		"${btns[@]}" --timeout="$timeout" --on-top &
	pid=$!
	# Pin the dialog to the middle of HDMI-1, whatever workspace it landed on.
	wid=
	for _ in {1..30}; do
		wid=$(xdotool search --onlyvisible --name "^${title}\$" 2>/dev/null | head -1) || true
		[[ -n "$wid" ]] && break
		sleep 0.1
	done
	if [[ -n "$wid" ]]; then
		i3-msg -q "[id=$wid] floating enable, move to output $OUT" || true
		read -r dw dh < <(xdotool getwindowgeometry --shell "$wid" | sed -nE 's/^(WIDTH|HEIGHT)=//p' | paste -sd' ')
		i3-msg -q "[id=$wid] move absolute position $((X + (W - dw) / 2)) px $((Y + (H - dh) / 2)) px" || true
	fi
	rc=0
	wait "$pid" || rc=$?
	[[ $rc -eq $target ]]
}

: >"$LOG"
echo none >"$RESULT"
safe
trap 'safe' EXIT

if ! challenge "Refresh test for this (right) monitor.\nEach rate gets $ROUNDS rounds; black screen = just wait.\nStart now?" 60; then
	log "not started (baseline at $SAFE not answered)"
	exit 0
fi
log "baseline $SAFE: passed"

for entry in "${CANDIDATES[@]}"; do
	IFS='|' read -r label mode line <<<"$entry"
	passed=0
	for ((round = 1; round <= ROUNDS; round++)); do
		safe
		sleep 2
		if ! set_rate "$label" "$mode" "$line"; then
			log "$label: xrandr refused"
			break
		fi
		sleep 3 # link training
		if challenge "Now at <b>${label} Hz</b>, round $round/$ROUNDS" "$ANSWER_S"; then
			log "$label round $round: passed"
			passed=$((passed + 1))
		else
			log "$label round $round: FAILED"
			break
		fi
	done
	if ((passed == ROUNDS)); then
		echo "$label|$mode|$line" >"$RESULT"
		log "winner: $label"
		trap - EXIT # keep the winning rate on
		exit 0
	fi
done
log "nothing above $SAFE passed; back at $SAFE"
