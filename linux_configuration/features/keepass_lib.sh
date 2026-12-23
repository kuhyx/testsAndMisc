#!/bin/bash
# keepass_lib.sh — sourced by keepass_sync.sh, keepass_phone.sh and
# keepass_autosync.sh: how to reach the cloud copy and the phone copy, and
# whether KeePassXC is in use. The caller has sourced config.env, defines die(),
# and sets DUFS_PASS for webdav mode.

sha() { sha256sum "$1" | cut -d' ' -f1; }

# --- cloud copy: file mode or webdav mode --------------------------------------
# remote_get <dest>   -> 0 if fetched, 1 if remote does not exist yet
# remote_hash         -> prints remote sha256, or empty if remote missing;
#                        returns 2 if that cannot be known now
# remote_put <src>    -> upload src as the new remote (atomic where possible)
remote_get() {
	local dest="$1"
	case "$REMOTE_MODE" in
	file)
		[[ -f "$REMOTE_FILE" ]] || return 1
		cp -f "$REMOTE_FILE" "$dest"
		;;
	webdav)
		curl -fsS -u "$DUFS_USER:$DUFS_PASS" -o "$dest" "$REMOTE_URL" 2>/dev/null || return 1
		;;
	*) die "unknown REMOTE_MODE: $REMOTE_MODE" ;;
	esac
}
remote_hash() {
	case "$REMOTE_MODE" in
	file) if [[ -f "$REMOTE_FILE" ]]; then sha "$REMOTE_FILE" || true; fi ;;
	webdav)
		# Only a real 404 means "no remote yet"; an outage (000) or any other
		# status is unknowable and must not be read as an empty remote.
		local out code
		out="$(mktemp)"
		code="$(curl -sS -u "$DUFS_USER:$DUFS_PASS" -o "$out" -w '%{http_code}' "${REMOTE_URL}?hash" 2>/dev/null || true)"
		case "$code" in
		200)
			cat "$out"
			rm -f "$out"
			;;
		404) rm -f "$out" ;;
		*)
			rm -f "$out"
			return 2
			;;
		esac
		;;
	esac
}
remote_put() {
	local src="$1"
	case "$REMOTE_MODE" in
	file)
		local dir
		dir="$(dirname "$REMOTE_FILE")"
		mkdir -p "$dir"
		cp -f "$src" "$REMOTE_FILE.tmp.$$" && mv -f "$REMOTE_FILE.tmp.$$" "$REMOTE_FILE"
		;;
	webdav)
		curl -fsS -u "$DUFS_USER:$DUFS_PASS" -T "$src" "$REMOTE_URL" -o /dev/null
		;;
	esac
}

# --- phone copy, over adb ------------------------------------------------------
readonly SERIAL="${ADB_SERIAL:-${ANDROID_SERIAL:-23181JEGR08034}}"
# shellcheck disable=SC2034 # used by the scripts that source this
readonly PHONE_DB=/sdcard/Documents/Passwords.kdbx

# Without 8 and 9 (lock files): the adb server this may start would keep them locked.
phone() { adb -s "$SERIAL" "$@" </dev/null 8>&- 9>&-; }
phone_there() { [[ "$(phone get-state 2>/dev/null || true)" == device ]]; }

# --- KeePassXC -----------------------------------------------------------------
# gui_busy: 0 while KeePassXC may hold an edit that is not in the file yet.
# Replacing the file then makes it ask "Merge / Overwrite / Discard", and two of
# those three lose passwords. Closed, locked, or a PC nobody touched for ten
# minutes is safe: KeePassXC then just reloads the file (tested with 2.8.0).
gui_busy() {
	pgrep -x keepassxc >/dev/null 2>&1 || return 1
	xdotool search --name '\[Locked\] - KeePassXC$' >/dev/null 2>&1 && return 1
	(($(xprintidle 2>/dev/null || echo 0) < 600000))
}
