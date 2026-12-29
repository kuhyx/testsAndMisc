#!/bin/bash
# Behaviour tests for the i3blocks morning_session block: the text that
# wake-alarm-strip.service wrote, the hidden state without a file or folder, an
# empty file, one line only, the config entry, and no forks.
# The runtime folder is a fixture, so the live session is never read.
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
REPO_DIR=$(cd -- "$SCRIPT_DIR/.." && pwd)
BLOCK="$REPO_DIR/i3blocks/morning_session.sh"
CONFIG="$REPO_DIR/i3blocks/config"
TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

readonly YELLOW='#F1FA8C'
readonly TEXT='● ◉ ○ ○ ◷ 08:48'

check() {
	local expected=$1 context=$2 actual
	actual=$(XDG_RUNTIME_DIR="$TMP_DIR" bash "$BLOCK")
	if [[ $actual != "$expected" ]]; then
		printf "FAIL: %s (expected '%s', actual '%s')\n" \
			"$context" "$expected" "$actual" >&2
		exit 1
	fi
}

hidden=$(printf '\n\n%s' "$YELLOW")
shown=$(printf '%s\n%s\n%s' "$TEXT" "$TEXT" "$YELLOW")

check "$hidden" 'no folder hides the block'
mkdir "$TMP_DIR/wake-alarm-strip"
check "$hidden" 'no file hides the block'
printf '%s\n' "$TEXT" >"$TMP_DIR/wake-alarm-strip/bar"
check "$shown" 'the text is shown as it is'
printf '%s\nmore\n' "$TEXT" >"$TMP_DIR/wake-alarm-strip/bar"
check "$shown" 'only the first line is shown'
: >"$TMP_DIR/wake-alarm-strip/bar"
check "$hidden" 'an empty file hides the block'

# wake-alarm sends RTMIN+13 (wake_alarm/_session_bar.py BAR_SIGNAL).
section=$(sed -n '/^\[morning_session\]/,/^$/p' "$CONFIG")
for line in 'command=~/.config/i3blocks/morning_session.sh' 'interval=30' 'signal=13'; do
	grep -qxF "$line" <<<"$section" || {
		printf 'FAIL: [morning_session] in the config has no line %s\n' "$line" >&2
		exit 1
	}
done

if command -v strace >/dev/null 2>&1; then
	XDG_RUNTIME_DIR="$TMP_DIR" strace -f -o "$TMP_DIR/trace" -e trace=execve \
		bash "$BLOCK" >/dev/null
	if [[ $(grep -c 'execve(' "$TMP_DIR/trace") != 1 ]]; then
		echo 'FAIL: the block starts other programs' >&2
		exit 1
	fi
fi

echo 'All morning_session block checks passed.'
