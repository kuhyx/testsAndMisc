#!/bin/bash

# ============================================================================
# Tutor status for i3blocks: today's credited tutor minutes.
#
# A click runs ~/src/tutor/run.sh, which starts the tutor if it is down and
# opens it in the browser -- nobody has to remember the port. Hidden once the
# daily cap is in: nothing left to earn, nothing to click.
#
# Sums detail.minutes of the ledger's credit rows dated today (legacy rows
# without it count 15, as earned_time does). It does not check their
# HMAC (that needs the key and Python); earned_time does, so this is a
# display, never the authority on what was paid.
#
# The tutor may run on another PC, whose ledger is not here. screen-locker
# syncs what each PC's tutor earned (reward units, not minutes); when that is
# more than this ledger's minutes are worth, the block shows it as a share of
# the full reward ("tutor 40%"). Not as minutes: the ask comes from the ledger
# too, and an old one asks for the wrong number (47 for 22 on 2026-12-24).
# ============================================================================

set -euo pipefail

readonly LEDGER="${TUTOR_LEDGER:-$HOME/.local/share/tutor/ledger.json}"
readonly SHARED="${TUTOR_SHARED:-$HOME/.local/share/screen_locker/gate_facts.json}"
# i3blocks' PATH has no ~/src: absolute path.
readonly RUN="${TUTOR_RUN:-$HOME/src/tutor/run.sh}"
# Minutes that earn the full reward today come from earned_time itself
# (tutor_quota_on: the year pace from 2026-12-14, the weekday quota before),
# the same call the tutor's own credit.target_minutes makes. No copy of the
# rule lives here: a copy of the weekday table showed 30 while the tutor
# asked 43. The ask is fixed at dawn (it reads earlier days only), so it is
# asked once a day and kept in a per-day cache, with the units of a full
# reward; no other tick starts Python.
readonly KEY_FILE="${TUTOR_LEDGER_KEY:-/etc/workout-locker/hmac.key}"
# i3blocks' PATH may lack the user site's python: absolute path.
readonly PYTHON="${TUTOR_PYTHON:-/usr/bin/python3}"
readonly TARGET_CACHE="${TUTOR_TARGET_CACHE:-${XDG_RUNTIME_DIR:-/run/user/$UID}/i3blocks-tutor-target}"

readonly YELLOW='#F1FA8C'
readonly ORANGE='#FFB86C'

emit() {
	# full_text, short_text, color — the three lines i3blocks reads.
	printf '%s\n%s\n%s\n' "$1" "$2" "$3"
}

# today_target <day>: prints the ask and the units of a full reward, from the
# cache when it is today's.
# Fails (prints nothing) when earned_time cannot give one.
today_target() {
	local day=$1 cached_day cached_target target
	local -r valid='^[1-9][0-9]* [1-9][0-9]*$'
	if [[ -r $TARGET_CACHE ]] && read -r cached_day cached_target <"$TARGET_CACHE" &&
		[[ $cached_day == "$day" && $cached_target =~ $valid ]]; then
		printf '%s' "$cached_target"
		return 0
	fi
	target=$("$PYTHON" -c '
import datetime, pathlib, sys
import earned_time
ask = earned_time.tutor_quota_on(
    pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]),
    datetime.date.fromisoformat(sys.argv[3]))
if ask is None:
    sys.exit(1)
print(ask, earned_time.TUTOR.max_units)
' "$LEDGER" "$KEY_FILE" "$day" 2>/dev/null) || return 1
	[[ $target =~ $valid ]] || return 1
	# Best effort: an unwritable cache only costs a fork per tick.
	if ! { printf '%s %s\n' "$day" "$target" >"$TARGET_CACHE.$$" &&
		mv -f "$TARGET_CACHE.$$" "$TARGET_CACHE"; } 2>/dev/null; then
		rm -f "$TARGET_CACHE.$$"
	fi
	printf '%s' "$target"
}

# shared_units <day>: the most units another PC's tutor earned on that day.
shared_units() {
	local units=0
	if [[ -e $SHARED ]] && ! units=$(jq --arg d "$1" \
		'[.devices[] | select(.day == $d) | .gates.tutor.answer // 0] | max // 0 | floor' \
		"$SHARED" 2>/dev/null); then
		printf 'tutor block: cannot read %s; this PC only\n' "$SHARED" >&2
		units=0
	fi
	printf '%s' "$units"
}

if [[ ${BLOCK_BUTTON:-0} -ne 0 ]]; then
	setsid -f "$RUN" >/dev/null 2>&1 || true
fi

if ! command -v jq >/dev/null 2>&1; then
	emit '⚙ tutor: no jq' '⚙ ?' "$ORANGE"
	exit 0
fi

printf -v today '%(%Y-%m-%d)T' -1
done_minutes=0
# No ledger yet is a real zero: the tutor creates it on the first credit.
if [[ -e $LEDGER ]]; then
	if ! done_minutes=$(jq --arg d "$today" \
		'[.entries[] | select(.kind == "credit" and .day == $d) | (.detail.minutes // 15)] | add // 0 | floor' \
		"$LEDGER" 2>/dev/null); then
		emit '⚙ tutor: ledger unreadable' '⚙ ?' "$ORANGE"
		exit 0
	fi
fi

# No ask (earned_time missing, key or ledger unreadable): say so, never hide
# and never guess a number.
if ! asked=$(today_target "$today"); then
	emit "⚙ tutor ${done_minutes}/? (no quota)" "⚙ ${done_minutes}/?" "$ORANGE"
	exit 0
fi
read -r TARGET FULL_UNITS <<<"$asked"
readonly TARGET FULL_UNITS
shared=$(shared_units "$today")

if ((done_minutes >= TARGET || shared >= FULL_UNITS)); then
	emit '' '' "$YELLOW"
	exit 0
fi
if ((shared > done_minutes * FULL_UNITS / TARGET)); then
	share="$((shared * 100 / FULL_UNITS))%"
	emit "⚙ tutor ${share}" "⚙ ${share}" "$YELLOW"
	exit 0
fi
emit "⚙ tutor ${done_minutes}/${TARGET}" "⚙ ${done_minutes}/${TARGET}" "$YELLOW"
