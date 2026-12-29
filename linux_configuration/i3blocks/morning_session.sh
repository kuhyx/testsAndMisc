#!/bin/bash

# ============================================================================
# Morning session for i3blocks: `● ◉ ○ ○ ◷ 08:48` while wake-alarm's morning
# session is started but not finished. One dot per step on the phone (done,
# next, later), then the time the screen locks return. Hidden otherwise.
#
# Owns no session logic: wake-alarm-strip.service checks the signature, date,
# outcome and cutoff of morning_session.json and writes the text to
# $XDG_RUNTIME_DIR/wake-alarm-strip/bar. It sends signal 13 (`signal=13` in the
# i3blocks config) on each change and once more when the session ends. systemd
# removes the folder when that service stops for any reason, so no file means
# no session; the 30 s interval only covers a service that was killed.
#
# This script's presence in ~/.config/i3blocks also tells wake-alarm that the
# bar has the block; without it wake-alarm floats its corner strip instead.
#
# Zero forks: only builtins run here.
# ============================================================================

set -euo pipefail

readonly BAR_FILE="${XDG_RUNTIME_DIR:-/run/user/$UID}/wake-alarm-strip/bar"
readonly YELLOW='#F1FA8C'

text=''
if [[ -r $BAR_FILE ]]; then
	# The service may remove the file between the test and the read.
	{ read -r text <"$BAR_FILE"; } 2>/dev/null || true
fi

# full_text, short_text, color: the three lines i3blocks reads.
printf '%s\n%s\n%s\n' "$text" "$text" "$YELLOW"
