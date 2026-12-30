#!/bin/bash
# Put /tmp and a second temp area, /var/disktmp, on the SSD, each capped.
#
# Sourced by fix_tmp_space.sh; the caller sets strict mode. Every function
# returns non-zero instead of exiting, so the tests can call them directly.
# Every path is env-overridable so tests/tmp_space_harness.sh can point it
# into a tmpdir (run_all.sh runs un-jailed in CI).
#
# Why: the stock /tmp is a tmpfs, so it takes RAM. At 30G it held 20 GB of
# leftovers and froze the PC (2026-12-04); at 8G it filled up and commands
# failed without a message (2026-12-24). An image of its own, not a plain
# directory on /, because it has a size limit, and because / is noatime while
# tmp_sweep.py must see when a file was last read.

TS_DROPIN_DIR="${TMP_MOUNT_DROPIN_DIR:-/etc/systemd/system/tmp.mount.d}"
TS_DISK_DROPIN_DIR="${DISKTMP_DROPIN_DIR:-/etc/systemd/system/var-disktmp.mount.d}"
TS_CHECK_UNIT="${TMP_IMAGES_CHECK_UNIT:-/etc/systemd/system/tmp-images-check.service}"
TS_FSTAB="${FSTAB_FILE:-/etc/fstab}"
TS_TMPFILES_DIR="${TMPFILES_CONF_DIR:-/etc/tmpfiles.d}"
TS_IMAGE_DIR="${DISKTMP_IMAGE_DIR:-/var/lib/disktmp}"
TS_MOUNT="${DISKTMP_MOUNT:-/var/disktmp}"
TS_TMP="${TMP_MOUNT_POINT:-/tmp}"
TS_IMAGE="${TS_IMAGE_DIR}/disktmp.img"
TS_TMP_IMAGE="${TS_IMAGE_DIR}/tmp.img"
readonly TS_SIZE=128G TS_TMP_SIZE=64G

TS_CHANGED=0 # set by any write; the second run reports "nothing changed"

ts_say() { printf 'tmp-space: %s\n' "$*"; }
ts_err() { printf 'tmp-space: ERROR: %s\n' "$*" >&2; }
ts_human() { numfmt --to=iec "$1"; }

# ts_fstab_line IMAGE MOUNTPOINT ATIME_OPTIONS
#
# nofail drops the mount's ordering before local-fs.target, and with it the
# ordering before systemd-tmpfiles-setup: in the vmbox guest tmpfiles started
# 22 ms before the mount finished, so its mode and the first files could hit
# the directory underneath instead of the image. x-systemd.before restores it.
#
# nobarrier: each commit in an image made / flush its own journal too, and
# every program on the PC waited for that (2026-12-30: a full stall 48% of the
# time with barriers, 30% without). The price: a power cut can leave an image
# with errors, so the unit below checks both before they are mounted.
ts_fstab_line() {
	printf '%s %s ext4 loop,nosuid,nodev,%s,nobarrier,discard,nofail,x-systemd.before=systemd-tmpfiles-setup.service 0 0\n' "$@"
}
ts_disk_line() { ts_fstab_line "$TS_IMAGE" "$TS_MOUNT" noatime; }
# lazytime keeps the access times in memory instead of writing each to the SSD.
ts_tmp_line() { ts_fstab_line "$TS_TMP_IMAGE" "$TS_TMP" strictatime,lazytime; }

# "d" keeps the files at boot and ages them after 10 days. Not "D", which empties
# the directory: sessions keep their work files there, and a restart must lose
# nothing (kuhy, 2026-12-27). Stale X locks go by systemd's own x11.conf.
ts_tmpfiles_body() { printf 'd %s 1777 root root 10d\n' "$TS_MOUNT"; }
# The name tmp.conf replaces systemd's own file, so its /var/tmp line is here.
ts_tmp_tmpfiles_body() {
	printf 'd %s 1777 root root 10d\nq /var/tmp 1777 root root 30d\n' "$TS_TMP"
}

# Always ends well: a check that fails must not keep /tmp from being mounted.
# "-p" repairs what is safe to repair and takes no time on a clean image; only
# then, for files that are temporary anyway, "-fy". A mounted image is skipped.
ts_check_unit_body() {
	cat <<UNIT
[Unit]
Description=Check the temp images before they are mounted
DefaultDependencies=no
RequiresMountsFor=${TS_IMAGE_DIR}
After=systemd-remount-fs.service local-fs-pre.target
Before=tmp.mount var-disktmp.mount

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'for i in ${TS_IMAGE} ${TS_TMP_IMAGE}; do [ -e "\$\$i" ] || continue; [ -z "\$\$(losetup -j "\$\$i")" ] || continue; e2fsck -p "\$\$i"; [ \$\$? -lt 4 ] || e2fsck -fy "\$\$i"; done; exit 0'
UNIT
}
ts_wants_check_body() {
	printf '[Unit]\nWants=tmp-images-check.service\nAfter=tmp-images-check.service\n'
}

# ts_fstype MOUNTPOINT — the filesystem type mounted exactly there, or "".
ts_fstype() { findmnt -no FSTYPE --mountpoint "$1" 2>/dev/null || true; }

# ts_write FILE BODY — write BODY to FILE unless it already holds exactly it.
ts_write() {
	local file="$1" body="$2"
	[[ -f "$file" && "$(cat "$file")" == "$body" ]] && return 0
	mkdir -p "$(dirname "$file")"
	printf '%s\n' "$body" >"$file"
	ts_say "wrote ${file}"
	TS_CHANGED=1
}

# ts_fstab_state MOUNTPOINT LINE — "ours", "old" (our line from before
# nobarrier), "foreign" (another line owns the mount point) or "absent".
ts_fstab_state() {
	if grep -qxF -- "$2" "$TS_FSTAB"; then
		echo ours
	elif grep -qxF -- "${2/nobarrier,/}" "$TS_FSTAB"; then
		echo old
	elif awk -v m="$1" '$1 !~ /^#/ && $2 == m { f = 1 } END { exit !f }' \
		"$TS_FSTAB"; then
		echo foreign
	else
		echo absent
	fi
}

# ts_check — refuse before the first write when something else owns a mount.
ts_check() {
	local type
	type="$(ts_fstype "$TS_TMP")"
	if [[ "$type" != tmpfs && "$type" != ext4 ]]; then
		ts_err "${TS_TMP} is not a tmpfs or our image; refusing to touch it"
		return 1
	fi
	if [[ "$(ts_fstab_state "$TS_MOUNT" "$(ts_disk_line)")" == foreign ]]; then
		ts_err "${TS_FSTAB} already has a different line for ${TS_MOUNT}"
		return 1
	fi
	if [[ "$(ts_fstab_state "$TS_TMP" "$(ts_tmp_line)")" == foreign ]]; then
		ts_err "${TS_FSTAB} already has a different line for ${TS_TMP}"
		return 1
	fi
}

# ts_apply_image IMAGE SIZE LABEL — a sparse ext4 image, made only once.
ts_apply_image() {
	# The directory stays searchable so --verify-only can stat the image as a
	# user; the image itself is 0600, it holds every user's temp files.
	mkdir -p "$TS_IMAGE_DIR"
	if [[ ! -e "$1" ]]; then
		truncate -s "$2" "$1" || return 1
		chmod 0600 "$1"
		mkfs.ext4 -F -q -m 0 -L "$3" "$1" || return 1
		ts_say "created ${1}"
		TS_CHANGED=1
	elif [[ "$(blkid -o value -s TYPE "$1" 2>/dev/null)" != ext4 ]]; then
		# Fail-closed: never reformat a file this script did not just make.
		ts_err "${1} exists but is not ext4; refusing to format it"
		return 1
	fi
}

# ts_apply_fstab MOUNTPOINT LINE
ts_apply_fstab() {
	local state new
	state="$(ts_fstab_state "$1" "$2")"
	[[ "$state" == ours ]] && return 0
	if [[ "$state" == old ]]; then
		new="$(mktemp "${TS_FSTAB}.XXXXXX")" || return 1
		awk -v old="${2/nobarrier,/}" -v new="$2" '{ print ($0 == old ? new : $0) }' \
			"$TS_FSTAB" >"$new" && chmod --reference="$TS_FSTAB" "$new" &&
			mv "$new" "$TS_FSTAB" || return 1
		ts_say "changed the line of ${1} in ${TS_FSTAB}"
		TS_CHANGED=1
		return 0
	fi
	# Fail-open on purpose: nofail lets the machine boot without the image,
	# and the 1777 directory underneath then takes the writes uncapped
	# instead of every command that uses it failing.
	printf '# Temp area on the SSD (fix_tmp_space.sh)\n%s\n' "$2" >>"$TS_FSTAB"
	ts_say "added ${1} to ${TS_FSTAB}"
	TS_CHANGED=1
}

ts_apply_files() {
	local before="$TS_CHANGED"
	TS_CHANGED=0 # from here on: did a file change that systemd has read
	ts_write "${TS_TMPFILES_DIR}/disktmp.conf" "$(ts_tmpfiles_body)"
	ts_write "${TS_TMPFILES_DIR}/tmp.conf" "$(ts_tmp_tmpfiles_body)"
	# The drop-in's tmpfs options would also apply to the unit systemd makes
	# from fstab, and ext4 refuses size=.
	if [[ -e "${TS_DROPIN_DIR}/size.conf" ]]; then
		rm -f "${TS_DROPIN_DIR}/size.conf" || return 1
		rmdir "$TS_DROPIN_DIR" 2>/dev/null || true
		ts_say "removed ${TS_DROPIN_DIR}/size.conf"
		TS_CHANGED=1
	fi
	ts_write "$TS_CHECK_UNIT" "$(ts_check_unit_body)"
	ts_write "${TS_DROPIN_DIR}/check.conf" "$(ts_wants_check_body)"
	ts_write "${TS_DISK_DROPIN_DIR}/check.conf" "$(ts_wants_check_body)"
	ts_apply_fstab "$TS_MOUNT" "$(ts_disk_line)" || return 1
	ts_apply_fstab "$TS_TMP" "$(ts_tmp_line)" || return 1
	if ((TS_CHANGED)); then
		systemctl daemon-reload || return 1
	fi
	TS_CHANGED=$((TS_CHANGED | before))
}

ts_apply_disk() {
	if [[ "$(ts_fstype "$TS_MOUNT")" != ext4 ]]; then
		mkdir -p "$TS_MOUNT"
		chmod 1777 "$TS_MOUNT" # the fail-open directory under the mount
		mount -T "$TS_FSTAB" "$TS_MOUNT" || return 1
		ts_say "mounted ${TS_MOUNT}"
		TS_CHANGED=1
	fi
	if [[ "$(stat -c %a "$TS_MOUNT")" != 1777 ]]; then
		chmod 1777 "$TS_MOUNT"
		TS_CHANGED=1
	fi
}

# ts_apply_nobarrier MOUNTPOINT — a mounted image gets the option at once.
ts_apply_nobarrier() {
	[[ "$(ts_fstype "$1")" == ext4 ]] || return 0
	[[ ",$(findmnt -no OPTIONS --mountpoint "$1")," == *,nobarrier,* ]] && return 0
	mount -o remount,nobarrier "$1" || return 1
	ts_say "${1} no longer waits for the disk"
	TS_CHANGED=1
}

# The images come first and fstab after them: a run that fails half-way leaves
# the next boot as it was.
ts_apply() {
	TS_CHANGED=0
	ts_check || return 1
	ts_apply_image "$TS_IMAGE" "$TS_SIZE" disktmp || return 1
	ts_apply_image "$TS_TMP_IMAGE" "$TS_TMP_SIZE" tmp || return 1
	ts_apply_files || return 1
	ts_apply_disk || return 1
	ts_apply_nobarrier "$TS_MOUNT" || return 1
	ts_apply_nobarrier "$TS_TMP" || return 1
	((TS_CHANGED == 0)) && ts_say "already applied, nothing changed"
	# Never mount over the live /tmp: it holds the sockets of X and tmux.
	if [[ "$(ts_fstype "$TS_TMP")" == tmpfs ]]; then
		ts_say "${TS_TMP} moves to the SSD at the next restart"
	fi
	return 0
}
