#!/usr/bin/env bash
# Tests for lib/tmp_space_verify.sh: every item it reports, and each drift.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=tmp_space_harness.sh
. "${SCRIPT_DIR}/tmp_space_harness.sh"

# shellcheck source=../tmp_space.sh
. "${FIXES_DIR}/lib/tmp_space.sh"
# shellcheck source=../tmp_space_verify.sh
. "${FIXES_DIR}/lib/tmp_space_verify.sh"

# drift_after WHAT WANT CMD... — break one thing; verify names it and fails.
drift_after() {
	local what="$1" want="$2" out
	shift 2
	ts_reset
	ts_apply >/dev/null 2>&1
	ts_restart
	"$@"
	out="$(ts_verify 2>&1)"
	_t_eq "1" "$?" "${what}: verify exits 1"
	_t_contains "$(grep 'DRIFT$' <<<"$out")" "$want" "${what}: verify names it"
}

ts_reset
before="$(find "${TEST_TMPDIR}/etc" -type f -exec sha256sum {} +)"
out="$(ts_verify 2>&1)"
_t_eq "1" "$?" "before: verify exits 1"
_t_contains "$out" "size.conf DRIFT" "before: the drop-in is drift"
_t_eq "$before" "$(find "${TEST_TMPDIR}/etc" -type f -exec sha256sum {} +)" \
	"before: verify writes nothing"

ts_apply >/dev/null 2>&1
out="$(ts_verify 2>&1)"
_t_eq "1" "$?" "applied, not restarted: verify exits 1"
_t_eq "1" "$(grep -c 'DRIFT$' <<<"$out")" "applied, not restarted: one item left"
_t_contains "$out" "still in RAM until a restart" "applied, not restarted: says so"

ts_restart
out="$(ts_verify 2>&1)"
_t_eq "0" "$?" "restarted: verify exits 0"
_t_lacks "$out" "DRIFT" "restarted: no drift"
_t_contains "$out" "64G image, mounted ext4, mode 1777" "restarted: /tmp is on disk"

drift_after "no mount" "not mounted" rm "$(_ts_fstype_fixture "${DISKTMP_MOUNT}")"
drift_after "wrong mode" "mode 755" chmod 755 "${TMP_MOUNT_POINT}"
drift_after "wrong size" "32G image" /usr/bin/truncate -s 32G "${DISKTMP_IMAGE_DIR}/tmp.img"
drift_after "no fstab line" "line in" sed -i '/tmp.img/d' "${FSTAB_FILE}"
drift_after "no check before the mount" "check.conf" rm "${DISKTMP_DROPIN_DIR}/check.conf"
drift_after "no check unit" "check.service" rm "${TMP_IMAGES_CHECK_UNIT}"
drift_after "no tmpfiles entry" "tmp.conf" rm "${TMPFILES_CONF_DIR}/tmp.conf"

echo
echo "tmp_space_verify: ${PASS} passed, ${FAIL} failed"
((FAIL == 0))
