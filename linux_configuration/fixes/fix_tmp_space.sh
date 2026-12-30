#!/bin/bash
# ============================================================================
# Put /tmp (64G) and a second temp area, /var/disktmp (128G), on the SSD.
#
# 1. Two sparse ext4 images in /var/lib/disktmp, loop-mounted through one
#    /etc/fstab line each. /tmp moves at the next restart only, never live:
#    the sockets of X and tmux are in it.
# 2. /etc/tmpfiles.d/{tmp,disktmp}.conf: files stay over a restart and go after
#    10 days (tmp_sweep.py cleans /tmp sooner).
# 3. tmp-images-check.service checks both images before they are mounted: they
#    use nobarrier, so a power cut can leave errors in them.
# 4. The old tmp.mount.d/size.conf (a size for /tmp in RAM) is removed.
#
# Idempotent: a second run changes nothing and says so.
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(dirname "$(readlink -f "$0")")"
readonly SCRIPT_DIR
SCRIPT_NAME="$(basename "$0")"
readonly SCRIPT_NAME
readonly REQUIRED_TOOLS=(findmnt stat mount systemctl truncate mkfs.ext4 e2fsck losetup blkid numfmt awk)

# shellcheck source=lib/tmp_space.sh
source "${SCRIPT_DIR}/lib/tmp_space.sh"
# shellcheck source=lib/tmp_space_verify.sh
source "${SCRIPT_DIR}/lib/tmp_space_verify.sh"

usage() {
	echo "Usage: sudo ${SCRIPT_NAME} [--verify-only]"
	echo "  (no option)    apply everything (root)"
	echo "  --verify-only  change nothing; print the state, exit 1 on drift"
	echo "  -h, --help     show this help"
}

require_tools() {
	local tool
	for tool in "${REQUIRED_TOOLS[@]}"; do
		if ! command -v "$tool" >/dev/null; then
			ts_err "${tool} not found"
			exit 1
		fi
	done
}

main() {
	local verify_only=false
	while (($# > 0)); do
		case "$1" in
		--verify-only) verify_only=true ;;
		-h | --help)
			usage
			exit 0
			;;
		*)
			usage >&2
			exit 2
			;;
		esac
		shift
	done
	if [[ "$verify_only" == true ]]; then
		require_tools
		ts_verify
		return
	fi
	if ((EUID != 0)); then
		ts_err "must run as root (sudo ${SCRIPT_NAME})"
		exit 1
	fi
	require_tools
	ts_apply
}

main "$@"
