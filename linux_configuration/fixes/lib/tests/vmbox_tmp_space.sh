#!/usr/bin/env bash
# lib/tests/vmbox_tmp_space.sh — prove fix_tmp_space.sh inside a vmbox guest.
#
# Runs INSIDE the guest, as root, one phase per call so every call stays
# under a minute. Never run it on the host: it writes /etc, creates the images
# and in the end hides one. Not named test_*.sh, so run_all.sh (and CI) never
# picks it up. From the host:
#
#   vm new tmpspace
#   vm repo tmpspace ~/src/testsAndMisc --worktree       # lands in ~/testsAndMisc
#   C=~/testsAndMisc/linux_configuration/fixes/lib/tests/vmbox_tmp_space.sh
#   vm run tmpspace "sudo bash $C before"   # red: --verify-only exits 1
#   vm run tmpspace "sudo bash $C apply"
#   vm run tmpspace "sudo bash $C again"
#   vm run tmpspace 'sudo systemctl reboot'; vm start tmpspace
#   vm run tmpspace "sudo bash $C rebooted" # /tmp is on disk
#   vm run tmpspace 'sudo systemctl reboot'; vm start tmpspace
#   vm run tmpspace "sudo bash $C kept"     # and a restart keeps it
#   vm run tmpspace 'sudo systemctl reboot'; vm start tmpspace
#   vm run tmpspace "sudo bash $C missing"  # no image: the machine still boots
#
# Each phase prints one OK/FAIL line per check and exits non-zero on any FAIL.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly FIXES="${HERE}/../.."
readonly ENTRY="${FIXES}/fix_tmp_space.sh"
readonly SWEEP="${FIXES}/tmp_sweep.py"
readonly USER_NAME="${SUDO_USER:?run through sudo from the guest user}"
readonly DROPIN=/etc/systemd/system/tmp.mount.d/size.conf
readonly IMAGES=/var/lib/disktmp
readonly CANARY=/tmp/vmbox-tmp-space-canary
readonly DISK_CANARY=/var/disktmp/vmbox-reboot-canary
FAILED=0

ok() { printf 'OK   %s\n' "$1"; }
bad() {
	printf 'FAIL %s\n' "$1"
	FAILED=1
}
# check WHAT CMD... — OK when CMD exits 0.
check() {
	local what="$1"
	shift
	if "$@" >/dev/null 2>&1; then ok "$what"; else bad "$what"; fi
}
as_user() { runuser -u "$1" -- "${@:2}"; }
fstype() { findmnt -no FSTYPE --mountpoint "$1"; }

check_x() {
	# The guest answers ssh some seconds before X is up.
	timeout 30 sh -c 'until [ -S /tmp/.X11-unix/X0 ]; do sleep 1; done' || true
	sleep 1
	check "X11 socket is there" test -S /tmp/.X11-unix/X0
	check "X server answers" as_user "$USER_NAME" env DISPLAY=:0 xset q
}

# The host's state: /tmp in RAM, with a size drop-in ext4 would refuse.
phase_before() {
	mkdir -p "$(dirname "$DROPIN")"
	printf '[Mount]\nOptions=mode=1777,strictatime,nosuid,nodev,size=8G\n' >"$DROPIN"
	systemctl daemon-reload
	as_user "$USER_NAME" sh -c ": >$CANARY"
	check "/tmp is a tmpfs" test "$(fstype /tmp)" = tmpfs
	if as_user "$USER_NAME" "$ENTRY" --verify-only; then
		bad "stock guest: --verify-only should report drift"
	else
		ok "stock guest: --verify-only exits non-zero (red)"
	fi
}

phase_apply() {
	"$ENTRY"
	check "the live /tmp is still the tmpfs" test "$(fstype /tmp)" = tmpfs
	check "the live /tmp kept its files" test -e "$CANARY"
	check_x
	check "the size drop-in is gone" test ! -e "$DROPIN"
	check "systemd's tmp.mount now names the image" \
		grep -q "${IMAGES}/tmp.img" /run/systemd/generator/tmp.mount
	check "systemd-analyze accepts tmp.mount" systemd-analyze verify --man=no tmp.mount
	findmnt --verify || true
	check "/var/disktmp is an ext4 loop mount" \
		grep -q '^/dev/loop[0-9]* ext4' <<<"$(findmnt -no SOURCE,FSTYPE /var/disktmp)"
	check "/var/disktmp is mode 1777" test "$(stat -c %a /var/disktmp)" = 1777
	check "the images are 128G and 64G" test "137438953472 68719476736" = \
		"$(stat -c %s "${IMAGES}/disktmp.img" "${IMAGES}/tmp.img" | xargs)"
	du -h "${IMAGES}"/*.img
	as_user "$USER_NAME" sh -c ": >$DISK_CANARY"
}

phase_again() {
	local out
	out="$("$ENTRY")"
	printf 'second run: %s\n' "$out"
	check "second run says nothing changed" grep -q 'nothing changed' <<<"$out"
	check "second run says a restart is needed" grep -q 'next restart' <<<"$out"
	out="$(as_user "$USER_NAME" "$ENTRY" --verify-only || true)"
	printf '%s\n' "$out"
	check "before the restart only /tmp itself is missing" \
		test "$(grep 'DRIFT$' <<<"$out")" = "$(grep 'still in RAM' <<<"$out")"
}

# The images were checked, and both mounts waited for that.
check_checked() {
	local done_at mount at
	journalctl -b -u tmp-images-check.service --no-pager -o cat
	check "both images were checked at this start" test 2 = \
		"$(journalctl -b -u tmp-images-check.service --no-pager -o cat | grep -cE '^(tmp|disktmp): (clean|recovering journal)')"
	done_at="$(systemctl show -P InactiveEnterTimestampMonotonic tmp-images-check.service)"
	for mount in tmp.mount var-disktmp.mount; do
		at="$(systemctl show -P InactiveExitTimestampMonotonic "$mount")"
		check "${mount} came after the check" test "$done_at" -gt 0 -a "$at" -ge "$done_at"
	done
	check "/tmp has nobarrier" grep -q nobarrier <<<"$(findmnt -no OPTIONS /tmp)"
	check "/var/disktmp has nobarrier" grep -q nobarrier <<<"$(findmnt -no OPTIONS /var/disktmp)"
}

phase_rebooted() {
	check_checked
	findmnt /tmp
	df -h /tmp
	check "/tmp is an ext4 loop mount" \
		grep -q '^/dev/loop[0-9]* ext4' <<<"$(findmnt -no SOURCE,FSTYPE /tmp)"
	check "/tmp is mode 1777, owned by root" \
		test "$(stat -c '%a %U' /tmp)" = "1777 root"
	check_x
	check "no unit failed" test -z "$(systemctl --failed --no-legend)"
	check "/var/disktmp kept its files over the restart" test -e "$DISK_CANARY"
	check "--verify-only exits 0 as root" "$ENTRY" --verify-only
	check "--verify-only exits 0 as the user" as_user "$USER_NAME" "$ENTRY" --verify-only
	check "a run now changes nothing" test 1 = "$("$ENTRY" | grep -c 'nothing changed')"

	as_user "$USER_NAME" sh -c "echo hello >$CANARY"
	touch -a -d '1 day ago' "$CANARY"
	as_user "$USER_NAME" cat "$CANARY" >/dev/null
	check "reading a file updates its access time" \
		test "$(stat -c %X "$CANARY")" -gt "$(($(date +%s) - 60))"
	as_user "$USER_NAME" mkdir -p /tmp/vmbox-dir/sub
	check "the sweep runs on it" /usr/bin/python3 "$SWEEP" --dry-run /tmp
	sync
	check "the file is inside the image" grep -q "${CANARY##*/}" \
		<<<"$(debugfs -R 'ls -l /' "${IMAGES}/tmp.img" 2>/dev/null)"
}

phase_kept() {
	check_checked
	check "/tmp is ext4" test "$(fstype /tmp)" = ext4
	check "the restart kept the file" grep -qx hello "$CANARY"
	check "the restart kept the directory" test -d /tmp/vmbox-dir/sub
	check_x
	check "no unit failed" test -z "$(systemctl --failed --no-legend)"
	mv "${IMAGES}/tmp.img" "${IMAGES}/hidden.img" # for the phase "missing"
}

phase_missing() {
	check "/tmp is a plain directory" test -z "$(fstype /tmp || true)"
	check "/tmp is mode 1777" test "$(stat -c %a /tmp)" = 1777
	check_x
	systemctl --failed --no-legend
	check "only the mount itself failed" test "tmp.mount" = \
		"$(systemctl --failed --no-legend --plain | awk '{print $1}')"
	if /usr/bin/python3 "$SWEEP" --dry-run /tmp; then
		bad "the sweep should leave a plain directory alone"
	else
		ok "the sweep leaves a plain directory alone"
	fi
	if "$ENTRY" --verify-only; then
		bad "--verify-only should report the missing image"
	else
		ok "--verify-only reports the missing image"
	fi
	mv "${IMAGES}/hidden.img" "${IMAGES}/tmp.img"
}

case "${1:-}" in
before) phase_before ;;
apply) phase_apply ;;
again) phase_again ;;
rebooted) phase_rebooted ;;
kept) phase_kept ;;
missing) phase_missing ;;
*)
	echo "Usage: $0 before|apply|again|rebooted|kept|missing" >&2
	exit 2
	;;
esac
exit "$FAILED"
