#!/bin/bash
# keepass_autosync.sh — keep the KeePass vault on this computer, in the cloud and
# on the phone the same, no matter how KeePassXC or KeePassDX was opened. Nobody
# has to run anything: keepass-autosync.path starts it when the vault is saved,
# keepass-autosync.timer every two minutes (a phone without Wi-Fi: every quarter
# of an hour, see phone_rests).
#
# No password is needed. For the cloud and for the phone it remembers the hash
# both copies had when they were last equal (base_cloud, base_phone):
#   * only one copy differs from it -> that copy is newer and replaces the other;
#   * both differ -> both hold new passwords. A window asks for the master
#     password once (never stored) and keepass_sync.sh / keepass_phone.sh merge.
# What keeps it from losing a password:
#   * a copy that is not a complete KDBX file (half written) never replaces one
#     that is; if it stays so, it gets the complete one back;
#   * the vault here is not replaced while KeePassXC may hold an open edit
#     (gui_busy), nor the phone's while KeePassDX is on its screen;
#   * a copy that changed since it was read is left for the next run;
#   * the vault here is backed up first (.backup_<time>_auto, newest 30 kept).
#
# Usage: keepass_autosync.sh [--merge]     --merge: ask for the password and merge

set -euo pipefail

SELF="$(readlink -f "$0")"
HERE="$(dirname "$SELF")"
readonly SELF HERE
readonly CONFIG="${KP_SYNC_CONFIG:-$HOME/.config/keepass-sync/config.env}"
readonly STATE_DIR="${KP_STATE_DIR:-$HOME/.config/keepass-sync}"
readonly SETTLE="${KP_SETTLE:-45}"         # s a damaged file or a conflict must last
readonly ASK_AGAIN="${KP_ASK_AGAIN:-3600}" # s until a closed window comes back
readonly KEEP_BACKUPS=30

log() { printf '[keepass-autosync] %s\n' "$*" >&2; }
die() {
	log "ERROR: $*"
	exit 1
}

[[ -f "$CONFIG" ]] || die "config $CONFIG missing — run setup_keepass_sync.sh first"
# shellcheck source=/dev/null
source "$CONFIG"
: "${LOCAL_DB:?LOCAL_DB not set in config}" "${REMOTE_MODE:?REMOTE_MODE not set in config}"
# shellcheck source=keepass_lib.sh
source "$HERE/keepass_lib.sh"
DUFS_PASS=""
if [[ "$REMOTE_MODE" == webdav ]]; then
	DUFS_PASS="${KP_DUFS_PW:-$(secret-tool lookup service "${KP_KEYRING_SERVICE:-keepass-sync}" key dufs 2>/dev/null || true)}"
fi
VAULT="$(readlink -m "$LOCAL_DB")"
readonly VAULT DUFS_PASS
export DISPLAY="${DISPLAY:-:0}"
mkdir -p "$STATE_DIR" "$(dirname "$VAULT")"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# --- helpers -------------------------------------------------------------------
vault_hash() { if [[ -f "$VAULT" ]]; then sha "$VAULT"; fi; }

# whole <file> -> 0 if it is a complete KDBX file. Needs no password: KDBX 4 has a
# plain checksum over its header and ends in an empty block.
whole() {
	[[ -s "$1" ]] && python3 - "$1" <<'PY'
import hashlib, struct, sys

data = open(sys.argv[1], "rb").read()
try:
    if data[:8] != bytes.fromhex("03d9a29a67fb4bb5"):
        sys.exit(1)
    major = struct.unpack_from("<H", data, 10)[0]
    pos, field = 12, None
    while field != 0:
        field = data[pos]
        fmt = "<I" if major >= 4 else "<H"
        size = struct.unpack_from(fmt, data, pos + 1)[0]
        pos += 1 + struct.calcsize(fmt) + size
    if major < 4:  # AES blocks up to the end
        sys.exit(not (len(data) > pos and (len(data) - pos) % 16 == 0))
    if hashlib.sha256(data[:pos]).digest() != data[pos : pos + 32]:
        sys.exit(1)
    pos, size = pos + 64, 1
    while size:
        size = struct.unpack_from("<I", data, pos + 32)[0]
        pos += 36 + size
    sys.exit(pos != len(data))
except (IndexError, struct.error):
    sys.exit(1)
PY
}

# settled <name> <value> -> 0 once the same value was seen SETTLE seconds ago
settled() {
	local file="$STATE_DIR/seen_$1" now since value
	now="$(date +%s)"
	if [[ -f "$file" ]]; then
		read -r since value <"$file" || true
		if [[ "$value" == "$2" ]]; then
			((now - since >= SETTLE))
			return
		fi
	fi
	echo "$now $2" >"$file"
	return 1
}

backup() { # backup <name> <file>
	local dir name="$1"
	dir="$(dirname "$VAULT")/.backup_$(date +%Y%m%d_%H%M%S)_auto"
	mkdir -p "$dir"
	[[ ! -f "$2" ]] || cp -f "$2" "$dir/$name.kdbx" || return 1
	find "$(dirname "$VAULT")" -maxdepth 1 -type d -name '.backup_*_auto' | sort | head -n "-$KEEP_BACKUPS" |
		while read -r dir; do rm -rf "$dir"; done
}

# --- the two other copies: cloud, phone ----------------------------------------
side_hash() { # prints the hash, or nothing if there is no file; fails if unknown
	local out
	case "$1" in
	cloud) remote_hash ;;
	phone)
		phone_there || return 2
		out="$(phone shell "if [ -e $PHONE_DB ]; then sha256sum $PHONE_DB; elif [ -d ${PHONE_DB%/*} ]; then echo none; fi; ip -br addr show wlan0 2>/dev/null | grep -q ' UP ' && echo wifi; true" 2>/dev/null)" || return 2
		if [[ "$out" == *wifi ]]; then rm -f "$TMP/away"; else : >"$TMP/away"; fi
		out="${out%wifi}"
		out="${out%%[[:space:]]*}"
		[[ -n "$out" ]] || return 2
		[[ "$out" == none ]] || printf '%s' "$out"
		;;
	esac
}
side_get() { # side_get <side> <dest>
	case "$1" in
	cloud) remote_get "$2" ;;
	phone) phone pull "$PHONE_DB" "$2" >/dev/null 2>&1 ;;
	esac
}
side_put() { # side_put <side> <file> <hash it must still have>
	case "$1" in
	cloud) [[ "$(remote_hash)" == "$3" ]] && remote_put "$2" ;;
	phone)
		if [[ "$(phone shell "dumpsys activity activities | grep ResumedActivity" 2>/dev/null || true)" == *com.kunzisoft.keepass* ]]; then
			log "KeePassDX is on the phone's screen: waiting"
			return 1
		fi
		phone push "$2" "$PHONE_DB.new" >/dev/null 2>&1 &&
			phone shell "h=\$(sha256sum $PHONE_DB 2>/dev/null); [ \"\${h%% *}\" = \"$3\" ] && mv $PHONE_DB.new $PHONE_DB || { rm -f $PHONE_DB.new; exit 1; }"
		;;
	esac
}

# --- one other copy against the vault here -------------------------------------
# Each look at a phone without Wi-Fi keeps its mobile radio on for some 10 s. So
# there, with both copies equal and nothing saved here since, one look in each
# quarter of an hour is enough. A vault saved here still goes to it at once.
quarter() { echo $(($(date +%s) / 900)); }
phone_rests() {
	[[ "$(cat "$STATE_DIR/phone_away" 2>/dev/null)" == "$(quarter)" ]] &&
		[[ "$(vault_hash)" == "$(cat "$STATE_DIR/base_phone" 2>/dev/null)" ]]
}

CHANGED=0 CONFLICT=0
sync_side() {
	local side="$1" base here there newer have="$TMP/$1.kdbx" here_ok=0 there_ok=0
	if [[ "$side" == phone ]] && phone_rests; then return 0; fi
	base="$(cat "$STATE_DIR/base_$side" 2>/dev/null || true)"
	there="$(side_hash "$side")" || return 0 # offline: the next run tries again
	here="$(vault_hash)"
	if [[ "$here" == "$there" ]]; then
		[[ "$here" == "$base" || -z "$here" ]] || echo "$here" >"$STATE_DIR/base_$side"
		rm -f "$STATE_DIR"/seen_{here,there,both}_"$side"
		if [[ "$side" == phone ]]; then
			if [[ -f "$TMP/away" ]]; then quarter >"$STATE_DIR/phone_away"; else rm -f "$STATE_DIR/phone_away"; fi
		fi
		return 0
	fi

	rm -f "$have"
	if [[ -n "$there" ]]; then
		side_get "$side" "$have" && [[ "$(sha "$have")" == "$there" ]] || return 0
		whole "$have" && there_ok=1
	fi
	cp -f "$VAULT" "$TMP/here.kdbx" 2>/dev/null || : >"$TMP/here.kdbx"
	[[ -z "$here" || "$(sha "$TMP/here.kdbx")" == "$here" ]] || return 0
	whole "$TMP/here.kdbx" && here_ok=1

	if ((! here_ok && ! there_ok)); then
		log "neither the vault here nor the $side copy is a complete KDBX file"
		return 1
	elif ((! here_ok)); then
		settled "here_$side" "${here:-none}" || return 0
		newer="$side"
	elif ((! there_ok)); then
		settled "there_$side" "${there:-none}" || return 0
		newer=here
	elif [[ "$there" == "$base" ]]; then
		newer=here
	elif [[ "$here" == "$base" ]]; then
		newer="$side"
	else
		settled "both_$side" "$here-$there" && CONFLICT=1
		return 0
	fi

	if [[ "$newer" == here ]]; then
		((there_ok)) || backup "$side-damaged" "$have" || return 1
		if side_put "$side" "$TMP/here.kdbx" "$there" && [[ "$(side_hash "$side")" == "$here" ]]; then
			echo "$here" >"$STATE_DIR/base_$side"
			log "vault here -> $side"
		fi
		return 0
	fi
	if gui_busy; then
		log "the $side copy is newer; KeePassXC is in use: waiting"
		return 0
	fi
	# set -e is off in here (called with ||): every step that matters is checked.
	backup PC "$VAULT" || return 1
	if ! cp -f "$have" "$VAULT.new" || [[ "$(sha "$VAULT.new")" != "$there" ]]; then
		rm -f "$VAULT.new"
		log "could not write beside $VAULT (disk full?)"
		return 1
	fi
	chmod --reference="$VAULT" "$VAULT.new" 2>/dev/null || chmod 600 "$VAULT.new"
	if [[ "$(vault_hash)" != "$here" ]]; then # saved this very moment
		rm -f "$VAULT.new"
		return 0
	fi
	mv -f "$VAULT.new" "$VAULT" || return 1
	echo "$there" >"$STATE_DIR/base_$side"
	CHANGED=1
	log "$side copy -> vault here"
}

sync_all() {
	local side _ rc=0
	# Up to three rounds: what the phone changed still has to reach the cloud.
	for _ in 1 2 3; do
		CHANGED=0 CONFLICT=0
		for side in cloud phone; do sync_side "$side" || rc=1; done
		((CHANGED)) || break
	done
	return "$rc"
}

# --- both copies changed: ask once, merge --------------------------------------
fullscreen() { # is a game or a video on the screen?
	local id
	id="$(xprop -root _NET_ACTIVE_WINDOW 2>/dev/null | grep -o '0x[0-9a-f]*')" || return 1
	[[ "$(xprop -id "$id" _NET_WM_STATE 2>/dev/null || true)" == *FULLSCREEN* ]]
}
offer_merge() {
	local asked=0
	[[ -f "$STATE_DIR/asked" ]] && asked="$(cat "$STATE_DIR/asked")"
	(($(date +%s) - asked >= ASK_AGAIN)) || return 0
	if gui_busy || fullscreen; then return 0; fi
	date +%s >"$STATE_DIR/asked"
	log "two copies changed: asking for the master password"
	# Its own unit: a window nobody answers must not stop the sync.
	systemd-run --user --quiet --collect --unit=keepass-merge "$SELF" --merge || log "the window is open already"
}

all_equal() { # every copy that can be reached now equals the vault here
	local side there
	for side in cloud phone; do
		there="$(side_hash "$side")" || continue
		[[ "$there" == "$(vault_hash)" ]] || return 1
	done
}
merge() {
	local text="Your passwords were changed in two places, for example here and on the phone.
Type your KeePass master password once and both changes are kept."
	while :; do
		KP_MASTER_PW="$(zenity --forms --title="KeePass" --text="$text" --add-password="Master password" 2>/dev/null)" || exit 0
		printf '%s\n' "$KP_MASTER_PW" | keepassxc-cli ls "$VAULT" >/dev/null 2>&1 && break
		text="That password does not open the vault. Nothing was changed. Try again."
	done
	export KP_MASTER_PW KP_ASK_GUI=1
	while gui_busy; do
		# Locked, KeePassXC holds no open edit. It refuses while one is open.
		timeout 10 keepassxc --lock >/dev/null 2>&1 || true
		sleep 1
		gui_busy || break
		zenity --question --no-markup --title="KeePass" --ok-label="Go on" --cancel-label="Later" \
			--text="An entry is still open in KeePassXC. Save it, then go on." 2>/dev/null || exit 0
	done
	exec 8>"$STATE_DIR/autosync.lock"
	flock -w 120 8 || die "another sync does not end"
	{
		bash "$HERE/keepass_sync.sh" && bash "$HERE/keepass_phone.sh"
	} 2>&1 | tee "$TMP/log" >&2 || true
	if all_equal; then
		sync_all
		rm -f "$STATE_DIR/asked"
		zenity --info --timeout=20 --no-markup --title="KeePass" --text="Done. Both changes are in one vault again." 2>/dev/null || true
	else
		zenity --error --no-markup --title="KeePass" --text="The changes are not merged yet. No password is lost; this window comes back in an hour.

$(tail -3 "$TMP/log")" 2>/dev/null || true
		exit 1
	fi
}

if [[ "${1:-}" == --merge ]]; then
	merge
	exit 0
fi
exec 8>"$STATE_DIR/autosync.lock"
flock -n 8 || exit 0
exec 9>"$STATE_DIR/lock" # keepass_sync.sh's own lock
flock -n 9 || exit 0
rc=0
sync_all || rc=1
if ((CONFLICT)); then offer_merge; else rm -f "$STATE_DIR/asked"; fi
exit "$rc"
