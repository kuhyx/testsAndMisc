#!/bin/bash
# Desktop priority: the desktop's apps get the disk and RAM before builds.
#
# Sourced by optimize_arch_desktop.sh; split out to keep it under the 250-line cap.
# Sourced rather than run, so it inherits the caller's strict mode and
# the helper functions and variables defined above the source line.

# _write_priority_dropin DIR UNIT BODY — write UNIT's drop-in under DIR.
# Returns 1 when the file already says so, so the caller can skip the reload.
_write_priority_dropin() {
	local file="$1/$2.d/60-desktop-priority.conf"
	local text="# Written by optimize_arch_desktop.sh (tweak_desktop_priority)."$'\n'"$3"
	[[ -f $file && $(<"$file") == "$text" ]] && return 1
	mkdir -p "${file%/*}"
	printf '%s\n' "$text" >"$file"
}

# ===================================================================
# 11. The desktop's apps before background builds
# ===================================================================
# Browser and other apps run in the user manager's app.slice; builds run in
# todoimpl.slice and capped.slice, which set their own low weight (20).
#   * Delegate: without "io" systemd ignores every IOWeight in a user unit.
#   * IOWeight=4500: systemd scales it to a bfq weight of 500 (25 to 1).
#   * MemoryLow: this much stays in RAM while others can be swapped out. A
#     parent without it protects nothing below it, hence the whole chain.
tweak_desktop_priority() {
	local system_dir="${SYSTEMD_UNIT_DIR:-/etc/systemd/system}"
	local user_dir="${SYSTEMD_USER_UNIT_DIR:-/etc/systemd/user}"
	local low="MemoryLow=8G" weight="IOWeight=4500" changed=false

	_write_priority_dropin "$system_dir" user.slice "[Slice]"$'\n'"$low" && changed=true
	_write_priority_dropin "$system_dir" user-.slice "[Slice]"$'\n'"$low" && changed=true
	_write_priority_dropin "$system_dir" user@.service \
		"[Service]"$'\n'"Delegate=cpu io memory pids"$'\n'"$low" && changed=true
	_write_priority_dropin "$user_dir" app.slice "[Slice]"$'\n'"$weight"$'\n'"$low" && changed=true
	_write_priority_dropin "$user_dir" session.slice "[Slice]"$'\n'"$weight" && changed=true

	if [[ $changed == "false" ]]; then
		log_ok "Desktop priority already set."
		return 0
	fi
	systemctl daemon-reload
	log_info "Desktop priority written; the disk weights start with the next login."
}
