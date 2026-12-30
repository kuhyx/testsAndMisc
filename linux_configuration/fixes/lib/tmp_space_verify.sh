#!/bin/bash
# fix_tmp_space.sh --verify-only: read-only report of every item ts_apply
# writes; sets TS_DRIFT and returns non-zero on any mismatch.
#
# Sourced after tmp_space.sh; uses its paths, constants and probes. Changes
# nothing, so it runs without root.

TS_DRIFT=0 # set on any mismatch

# ts_report WHAT OK — one verify line; OK=0 marks drift.
ts_report() {
	if (($2)); then
		ts_say "$1"
	else
		ts_say "$1 DRIFT"
		TS_DRIFT=1
	fi
}

# ts_report_file FILE BODY — drift unless FILE holds exactly BODY.
ts_report_file() {
	local ok=0
	[[ -f "$1" && "$(cat "$1")" == "$2" ]] && ok=1
	ts_report "$1" "$ok"
}

# ts_verify_area MOUNTPOINT IMAGE SIZE FSTAB_LINE
ts_verify_area() {
	local size=0 mode type fstab_ok=0
	[[ "$(ts_fstab_state "$1" "$4")" == ours ]] && fstab_ok=1
	ts_report "${1} line in ${TS_FSTAB}" "$fstab_ok"
	[[ -f "$2" ]] && size="$(stat -c %s "$2")"
	type="$(ts_fstype "$1")"
	if [[ "$type" == tmpfs ]]; then
		ts_report "${1} $(ts_human "$size") image, still in RAM until a restart" 0
		return 0
	elif [[ "$type" != ext4 ]]; then
		ts_report "${1} $(ts_human "$size") image, not mounted" 0
		return 0
	fi
	mode="$(stat -c %a "$1")"
	ts_report "${1} $(ts_human "$size") image, mounted ext4, mode ${mode}" \
		$((size == $(numfmt --from=iec "$3") && mode == 1777))
}

# ts_verify — read-only; works without root.
ts_verify() {
	TS_DRIFT=0
	ts_verify_area "$TS_MOUNT" "$TS_IMAGE" "$TS_SIZE" "$(ts_disk_line)"
	ts_verify_area "$TS_TMP" "$TS_TMP_IMAGE" "$TS_TMP_SIZE" "$(ts_tmp_line)"
	ts_report_file "${TS_TMPFILES_DIR}/disktmp.conf" "$(ts_tmpfiles_body)"
	ts_report_file "${TS_TMPFILES_DIR}/tmp.conf" "$(ts_tmp_tmpfiles_body)"
	ts_report_file "$TS_CHECK_UNIT" "$(ts_check_unit_body)"
	ts_report_file "${TS_DROPIN_DIR}/check.conf" "$(ts_wants_check_body)"
	ts_report_file "${TS_DISK_DROPIN_DIR}/check.conf" "$(ts_wants_check_body)"
	local no_dropin=1
	[[ -e "${TS_DROPIN_DIR}/size.conf" ]] && no_dropin=0
	ts_report "no ${TS_DROPIN_DIR}/size.conf" "$no_dropin"
	return "$TS_DRIFT"
}
