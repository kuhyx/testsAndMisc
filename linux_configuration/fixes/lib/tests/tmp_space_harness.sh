#!/usr/bin/env bash
# lib/tests/tmp_space_harness.sh — shared setup for the tmp_space.sh tests.
#
# Sourced, not executed. Builds on lib_test_core.sh and adds a fake machine:
#
#   * every path tmp_space.sh writes (the tmp.mount drop-in, fstab, the
#     tmpfiles.d entries, the images, both mount points) is pointed into
#     $TEST_TMPDIR through the lib's env overrides;
#   * findmnt, mount, systemctl, mkfs.ext4 and blkid are stubs that read and
#     update fixture files in $DEV, so a second run sees the result of the
#     first (truncate is logged, then real: a sparse 128G file costs nothing
#     and gives verify a real apparent size).
#
# run_all.sh runs UN-jailed in CI, so these overrides are
# the only thing between the suite and the real /etc/fstab.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FIXES_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"
export FIXES_DIR # read by the test files

# shellcheck source=lib_test_core.sh
. "${SCRIPT_DIR}/lib_test_core.sh"

# Read by the lib under test, never by this harness; export makes it explicit.
export TMP_MOUNT_DROPIN_DIR="${TEST_TMPDIR}/etc/tmp.mount.d"
export DISKTMP_DROPIN_DIR="${TEST_TMPDIR}/etc/var-disktmp.mount.d"
export TMP_IMAGES_CHECK_UNIT="${TEST_TMPDIR}/etc/tmp-images-check.service"
export FSTAB_FILE="${TEST_TMPDIR}/etc/fstab"
export TMPFILES_CONF_DIR="${TEST_TMPDIR}/etc/tmpfiles.d"
export DISKTMP_IMAGE_DIR="${TEST_TMPDIR}/var/lib/disktmp"
export DISKTMP_MOUNT="${TEST_TMPDIR}/var/disktmp"
export TMP_MOUNT_POINT="${TEST_TMPDIR}/tmp"

# Fixture names: findmnt reports FSTYPE from fstype<path with / as _>.
_ts_fstype_fixture() {
	printf '%s/fstype%s' "${DEV}" "${1//\//_}"
}

_ts_stubs() {
	_t_stub_stdin findmnt <<'STUB'
target="${*: -1}"
f="${LIB_TEST_DEV}/fstype${target//\//_}"
[[ -f "$f" ]] || exit 1
if [[ "$*" == *OPTIONS* ]]; then
	cat "${LIB_TEST_DEV}/options${target//\//_}" 2>/dev/null || echo rw
	exit 0
fi
cat "$f"
STUB
	_t_stub_stdin mount <<'STUB'
[[ -f "${LIB_TEST_DEV}/mount_fails" ]] && exit 32
target="${*: -1}"
# Both the fstab line and a remount give the option.
printf 'rw,nobarrier\n' >"${LIB_TEST_DEV}/options${target//\//_}"
printf 'ext4\n' >"${LIB_TEST_DEV}/fstype${target//\//_}"
STUB
	_t_stub systemctl 'exit 0'
	_t_stub_stdin truncate <<'STUB'
exec /usr/bin/truncate "$@"
STUB
	_t_stub_stdin mkfs.ext4 <<'STUB'
[[ -f "${LIB_TEST_DEV}/mkfs_fails" ]] && exit 1
printf 'ext4\n' >"${LIB_TEST_DEV}/blkid_type"
STUB
	_t_stub_stdin blkid <<'STUB'
[[ -f "${LIB_TEST_DEV}/blkid_type" ]] || exit 2
cat "${LIB_TEST_DEV}/blkid_type"
STUB
}

# ts_reset — the machine before: /tmp a tmpfs with the old size drop-in, no
# image, fstab with one line.
ts_reset() {
	_t_reset_calls
	rm -rf "${TEST_TMPDIR:?}/etc" "${TEST_TMPDIR:?}/var" "${TMP_MOUNT_POINT}"
	rm -f "${DEV}"/fstype* "${DEV}"/options* "${DEV}/blkid_type" "${DEV}/mount_fails" \
		"${DEV}/mkfs_fails"
	mkdir -p "${TMP_MOUNT_DROPIN_DIR}" "${TMP_MOUNT_POINT}"
	printf '[Mount]\nOptions=size=8G\n' >"${TMP_MOUNT_DROPIN_DIR}/size.conf"
	printf 'UUID=abc / ext4 rw,noatime 0 1\n' >"${FSTAB_FILE}"
	printf 'tmpfs\n' >"$(_ts_fstype_fixture "${TMP_MOUNT_POINT}")"
}

# ts_restart — what the next boot does with the fstab line for /tmp.
ts_restart() {
	printf 'ext4\n' >"$(_ts_fstype_fixture "${TMP_MOUNT_POINT}")"
	printf 'rw,nobarrier\n' >"${DEV}/options${TMP_MOUNT_POINT//\//_}"
	chmod 1777 "${TMP_MOUNT_POINT}"
}

_ts_stubs
