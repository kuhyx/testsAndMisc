#!/usr/bin/env bash
# lib/tests/test_arch_priority.sh — tests for arch_priority.sh.
#
# Calls go through _t_run rather than `out="$(...)"`: command substitution
# forks a subshell, and kcov does not register a lib whose first execution
# happens inside one.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=arch_desktop_harness.sh
. "${SCRIPT_DIR}/arch_desktop_harness.sh"

# shellcheck source=../arch_priority.sh
. "${FIXES_DIR}/lib/arch_priority.sh"

NAME="60-desktop-priority.conf"

printf '\n-- tweak_desktop_priority --\n'

# Case 1: nothing there yet -> every level of the chain is written, one reload.
arch_desktop_reset
_t_run tweak_desktop_priority
_t_eq "0" "$?" "tweak_desktop_priority: returns 0"
for unit in user.slice user-.slice user@.service; do
	_t_contains "$(cat "${SYSTEMD_UNIT_DIR}/${unit}.d/${NAME}")" "MemoryLow=8G" \
		"tweak_desktop_priority: ${unit} keeps RAM for the desktop"
done
_t_contains "$(cat "${SYSTEMD_UNIT_DIR}/user@.service.d/${NAME}")" "Delegate=cpu io memory pids" \
	"tweak_desktop_priority: the user manager may use disk weights"
_t_contains "$(cat "${SYSTEMD_USER_UNIT_DIR}/app.slice.d/${NAME}")" "IOWeight=4500" \
	"tweak_desktop_priority: apps go first on the disk"
_t_contains "$(cat "${SYSTEMD_USER_UNIT_DIR}/session.slice.d/${NAME}")" "IOWeight=4500" \
	"tweak_desktop_priority: the session goes first on the disk"
_t_contains "$(_t_calls)" "systemctl daemon-reload" \
	"tweak_desktop_priority: reloads systemd"

# Case 2: a second run changes nothing and does not reload.
_t_reset_calls
_t_run tweak_desktop_priority
_t_contains "$out" "already set" "tweak_desktop_priority: second run is a no-op"
_t_lacks "$(_t_calls)" "daemon-reload" \
	"tweak_desktop_priority: second run does not reload"

# Case 3: a changed file is put back.
printf 'OLD\n' >"${SYSTEMD_USER_UNIT_DIR}/app.slice.d/${NAME}"
_t_run tweak_desktop_priority
_t_lacks "$(cat "${SYSTEMD_USER_UNIT_DIR}/app.slice.d/${NAME}")" "OLD" \
	"tweak_desktop_priority: rewrites a file that differs"

printf '\narch_priority: %d passed, %d failed\n' "$PASS" "$FAIL"
[[ $FAIL -eq 0 ]]
