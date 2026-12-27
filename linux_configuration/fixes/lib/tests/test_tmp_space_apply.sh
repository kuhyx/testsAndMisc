#!/usr/bin/env bash
# Tests for lib/tmp_space.sh: ts_apply with /tmp in RAM, a second run,
# and every refusal (fail-closed) path.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=tmp_space_harness.sh
. "${SCRIPT_DIR}/tmp_space_harness.sh"

# shellcheck source=../tmp_space.sh
. "${FIXES_DIR}/lib/tmp_space.sh"
# shellcheck source=../tmp_space_verify.sh
. "${FIXES_DIR}/lib/tmp_space_verify.sh"

image="${DISKTMP_IMAGE_DIR}/disktmp.img"
tmp_image="${DISKTMP_IMAGE_DIR}/tmp.img"
tail_opts="discard,nofail,x-systemd.before=systemd-tmpfiles-setup.service 0 0"

# --- first run ---------------------------------------------------------------

ts_reset
out="$(ts_apply 2>&1)"
_t_eq "0" "$?" "apply: exits 0 with /tmp in RAM"
calls="$(_t_calls)"
fstab="$(cat "${FSTAB_FILE}")"
_t_contains "$fstab" "UUID=abc / ext4 rw,noatime 0 1" \
	"apply: keeps the existing fstab lines"
_t_contains "$fstab" \
	"${image} ${DISKTMP_MOUNT} ext4 loop,nosuid,nodev,noatime,${tail_opts}" \
	"apply: adds the disk area to fstab"
_t_contains "$fstab" \
	"${tmp_image} ${TMP_MOUNT_POINT} ext4 loop,nosuid,nodev,strictatime,lazytime,${tail_opts}" \
	"apply: adds /tmp to fstab, with access times for tmp_sweep.py"
if [[ -e "${TMP_MOUNT_DROPIN_DIR}" ]]; then
	_t_fail "apply: the tmpfs drop-in is still there, ext4 would refuse it"
else
	_t_pass "apply: removes the tmpfs drop-in"
fi
_t_eq "d ${TMP_MOUNT_POINT} 1777 root root 10d
q /var/tmp 1777 root root 30d" "$(cat "${TMPFILES_CONF_DIR}/tmp.conf")" \
	"apply: /tmp keeps its files at boot, /var/tmp keeps systemd's own rule"
_t_eq "d ${DISKTMP_MOUNT} 1777 root root 10d" \
	"$(cat "${TMPFILES_CONF_DIR}/disktmp.conf")" \
	"apply: the disk area keeps its files at boot"
_t_eq "1" "$(grep -c '^systemctl daemon-reload' <<<"$calls")" \
	"apply: reloads systemd exactly once"
_t_lacks "$calls" "systemctl restart" "apply: never restarts a unit"
_t_lacks "$calls" "umount" "apply: never unmounts anything"
_t_eq "mount -T ${FSTAB_FILE} ${DISKTMP_MOUNT}" "$(grep '^mount ' <<<"$calls")" \
	"apply: mounts the disk area and never touches the live /tmp"
_t_contains "$calls" "truncate -s 128G ${image}" "apply: a 128G disk image"
_t_contains "$calls" "truncate -s 64G ${tmp_image}" "apply: a 64G /tmp image"
_t_contains "$calls" "mkfs.ext4 -F -q -m 0 -L tmp ${tmp_image}" \
	"apply: formats the /tmp image without reserved blocks"
_t_eq "1777" "$(stat -c %a "${DISKTMP_MOUNT}")" \
	"apply: the disk area is world-writable with the sticky bit"
_t_eq "600 600" "$(stat -c %a "$image" "$tmp_image" | xargs)" \
	"apply: the images are readable by root only"
_t_contains "$out" "at the next restart" "apply: says when /tmp moves"

# --- later runs change nothing -----------------------------------------------

_t_reset_calls
out="$(ts_apply 2>&1)"
_t_eq "0" "$?" "apply again: exits 0"
calls="$(_t_calls)"
_t_contains "$out" "nothing changed" "apply again: says nothing changed"
_t_eq "" "$(grep -E '^(systemctl|mount|mkfs|truncate)' <<<"$calls")" \
	"apply again: no reload, no mount, no format"
_t_eq "$fstab" "$(cat "${FSTAB_FILE}")" "apply again: fstab unchanged"
ts_restart
_t_lacks "$(ts_apply 2>&1)" "restart" "after the restart: nothing is pending"

# --- refusals: each fails closed and writes nothing it should not ------------

ts_reset
printf 'btrfs\n' >"$(_ts_fstype_fixture "${TMP_MOUNT_POINT}")"
out="$(ts_apply 2>&1)"
_t_eq "1" "$?" "another /tmp: apply fails"
_t_contains "$out" "refusing to touch it" "another /tmp: says why"
_t_eq "0" "$(_t_calls | grep -vc '^findmnt')" "another /tmp: only probes"

for mount in "${DISKTMP_MOUNT}" "${TMP_MOUNT_POINT}"; do
	ts_reset
	printf '/dev/sdb1 %s ext4 rw 0 2\n' "$mount" >>"${FSTAB_FILE}"
	before="$(cat "${FSTAB_FILE}")"
	out="$(ts_apply 2>&1)"
	_t_eq "1" "$?" "foreign fstab line for ${mount##*/}: apply fails"
	_t_contains "$out" "already has a different line" "foreign fstab line: says why"
	_t_eq "$before" "$(cat "${FSTAB_FILE}")" "foreign fstab line: fstab unchanged"
done

ts_reset
mkdir -p "${DISKTMP_IMAGE_DIR}"
printf 'data' >"$image"
printf 'xfs\n' >"${DEV}/blkid_type"
out="$(ts_apply 2>&1)"
_t_eq "1" "$?" "foreign image: apply fails"
_t_contains "$out" "not ext4" "foreign image: says why"
_t_lacks "$(_t_calls)" "mkfs" "foreign image: is never reformatted"

ts_reset
: >"${DEV}/mkfs_fails"
before="$(cat "${FSTAB_FILE}")"
ts_apply >/dev/null 2>&1
_t_eq "1" "$?" "format failure: apply fails"
_t_eq "$before" "$(cat "${FSTAB_FILE}")" "format failure: the next boot is as before"

ts_reset
: >"${DEV}/mount_fails"
ts_apply >/dev/null 2>&1
_t_eq "1" "$?" "mount failure: apply fails"

echo
echo "tmp_space_apply: ${PASS} passed, ${FAIL} failed"
((FAIL == 0))
