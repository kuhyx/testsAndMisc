#!/bin/bash
# keepass_phone.sh — make the phone's KeePass vault and the PC's one vault the
# same: merge the phone copy into the PC vault, publish that to the cloud, write
# the result back to the phone.
#
# KeePassDX has no sync of its own, so the phone copy is a plain file
# ($PHONE_DB) moved over adb. Same rules as keepass_sync.sh: entries are merged,
# never overwritten; the PC vault is backed up first; the phone file is replaced
# only if it did not change meanwhile. Without a phone on adb it does nothing.
#
# Usage: keepass_phone.sh [--open]     --open: show the vault in KeePassDX after
# The master password comes from KP_MASTER_PW (keepass-open passes it), else it
# is asked for. If the phone copy has another password, that one is asked too;
# afterwards the PC's master password opens both. Nobody has to run this:
# keepass_autosync.sh does, when both copies were changed.

set -euo pipefail

HERE="$(dirname "$(readlink -f "$0")")"
readonly CONFIG="${KP_SYNC_CONFIG:-$HOME/.config/keepass-sync/config.env}"
readonly PHONE_URI="content://com.android.externalstorage.documents/document/primary%3ADocuments%2FPasswords.kdbx"
readonly KEEPASSDX=com.kunzisoft.keepass.libre

log() { printf '[keepass-phone] %s\n' "$*" >&2; }
die() {
	printf '[keepass-phone] ERROR: %s\n' "$*" >&2
	exit 1
}

OPEN=0
[[ "${1:-}" == "--open" ]] && OPEN=1

[[ -f "$CONFIG" ]] || die "config $CONFIG missing — run setup_keepass_sync.sh first"
# shellcheck source=/dev/null
source "$CONFIG"
: "${LOCAL_DB:?LOCAL_DB not set in config}"

# sha, phone, phone_there, gui_busy
# shellcheck source=keepass_lib.sh
source "$HERE/keepass_lib.sh"
if ! phone_there; then
	log "phone not on adb — skipped"
	exit 0
fi

# An edit that is still open in KeePassXC could be lost.
gui_busy && die "KeePassXC is open — close or lock it, then run this again"

ask() { # ask <prompt> -> stdout; in a window when there is no terminal (KP_ASK_GUI)
	local pw
	if [[ -n "${KP_ASK_GUI:-}" ]]; then
		zenity --forms --title="KeePass" --text="$1" --add-password="Password" 2>/dev/null
		return
	fi
	read -r -s -p "$1: " pw
	echo >&2
	printf '%s' "$pw"
}
opens() { printf '%s\n' "$2" | keepassxc-cli ls "$1" >/dev/null 2>&1; }
phone_sha() { phone shell "sha256sum $PHONE_DB 2>/dev/null" | cut -d' ' -f1; }

KP_MASTER_PW="${KP_MASTER_PW:-$(ask "KeePass master password")}"
export KP_MASTER_PW
opens "$LOCAL_DB" "$KP_MASTER_PW" || die "that password does not open $LOCAL_DB — nothing changed"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# --- phone -> PC -------------------------------------------------------------
before="$(phone_sha)"
if [[ -n "$before" && "$before" != "$(sha "$LOCAL_DB")" ]]; then
	phone pull "$PHONE_DB" "$TMP/phone.kdbx" >/dev/null || die "could not read the phone copy — nothing changed"
	phone_pw="$KP_MASTER_PW"
	if ! opens "$TMP/phone.kdbx" "$phone_pw"; then
		phone_pw="$(ask "The phone copy has another password; its password")"
		opens "$TMP/phone.kdbx" "$phone_pw" || die "that does not open the phone copy — nothing changed"
	fi
	bdir="$(dirname "$LOCAL_DB")/.backup_$(date +%Y%m%d_%H%M%S)_phone"
	mkdir -p "$bdir"
	cp -f "$LOCAL_DB" "$bdir/PC.kdbx"
	cp -f "$TMP/phone.kdbx" "$bdir/phone.kdbx"
	# Merge a copy: a failed merge must not leave a half-written vault behind.
	cp -f "$LOCAL_DB" "$TMP/merged.kdbx"
	printf '%s\n%s\n' "$KP_MASTER_PW" "$phone_pw" |
		keepassxc-cli merge "$TMP/merged.kdbx" "$TMP/phone.kdbx" >"$TMP/merge.log" 2>/dev/null ||
		die "merge failed — nothing changed"
	opens "$TMP/merged.kdbx" "$KP_MASTER_PW" || die "the merged vault does not open — nothing changed"
	cp -f "$TMP/merged.kdbx" "$LOCAL_DB"
	log "phone copy merged into the PC vault ($(grep -c $'^\t' "$TMP/merge.log" || true) changes); both old files are in $bdir"
fi

# --- PC <-> cloud --------------------------------------------------------------
bash "$HERE/keepass_sync.sh" || log "cloud sync failed; the next keepass-open retries it"

# --- PC -> phone ---------------------------------------------------------------
if [[ "$before" != "$(sha "$LOCAL_DB")" ]]; then
	[[ "$(phone_sha)" == "$before" ]] || die "the phone copy changed meanwhile — run this again"
	phone push "$LOCAL_DB" "$PHONE_DB" >/dev/null || die "could not write the phone copy — run this again"
	[[ "$(phone_sha)" == "$(sha "$LOCAL_DB")" ]] || die "the phone copy is damaged — run this again"
fi
log "phone, PC and cloud: one vault"

if ((OPEN)); then
	phone shell "am start -a android.intent.action.VIEW -d '$PHONE_URI' -t application/octet-stream --grant-read-uri-permission --grant-write-uri-permission --grant-persistable-uri-permission -p $KEEPASSDX" >/dev/null 2>&1 &&
		log "KeePassDX is open on the phone, waiting for the password"
fi
