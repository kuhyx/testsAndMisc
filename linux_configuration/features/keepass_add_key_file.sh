#!/bin/bash
# keepass_add_key_file.sh: put a key file into the KeePass vault as an attachment.
#
# Asks for the vault password once, in the terminal. Works on a copy and
# replaces the vault only after the file read back from that copy is identical.
#
# Usage: keepass_add_key_file.sh <vault.kdbx> <entry title> <file> [small.kdbx]
#   small.kdbx: also make a vault with only this entry and the same password,
#               for keeping on another machine without all the other passwords.
set -euo pipefail
umask 077

(($# >= 3)) || {
	echo "usage: $(basename "$0") <vault.kdbx> <entry title> <file> [small.kdbx]" >&2
	exit 2
}
HERE=$(dirname "$(readlink -f "$0")")
VAULT=$(readlink -f "$1")
readonly HERE VAULT TITLE="$2" FILE="$3" SMALL="${4:-}"
readonly LOCK="${KP_STATE_DIR:-$HOME/.config/keepass-sync}/autosync.lock" # keepass_autosync.sh's
[[ -s $VAULT && -s $FILE ]] || {
	echo "not found: $1 or $3" >&2
	exit 2
}
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# kp COMMAND ARGS...: the password goes in on stdin, arguments show up in ps.
kp() { printf '%s\n' "$PW" | keepassxc-cli "$1" -q "${@:2}"; }
# put DB: add the entry with the file to DB and compare what comes back.
put() {
	local name
	name=$(basename "$FILE")
	kp show "$1" "$TITLE" >/dev/null 2>&1 || kp add "$1" "$TITLE"
	kp attachment-import -f "$1" "$TITLE" "$name" "$FILE"
	kp attachment-export "$1" "$TITLE" "$name" "$TMP/back"
	cmp "$FILE" "$TMP/back"
	rm -f "$TMP/back"
}

while :; do
	PW=$("$HERE/keepass_ask_password.sh") || exit 1
	kp ls "$VAULT" >/dev/null 2>&1 && break
	echo "That password does not open the vault. Nothing was changed. Try again."
done

if [[ -n $SMALL ]]; then
	printf '%s\n%s\n' "$PW" "$PW" | keepassxc-cli db-create -q -p "$TMP/small.kdbx" >/dev/null
	put "$TMP/small.kdbx"
	mv -f "$TMP/small.kdbx" "$SMALL"
fi

mkdir -p "$(dirname "$LOCK")"
exec 8>"$LOCK"
flock -w 120 8 || {
	echo "the vault sync does not end; the vault was not changed" >&2
	exit 1
}
before=$(sha256sum <"$VAULT")
cp "$VAULT" "$TMP/vault.kdbx"
put "$TMP/vault.kdbx"
[[ $(sha256sum <"$VAULT") == "$before" ]] || {
	echo "the vault was changed meanwhile, so it was left alone. Run this again." >&2
	exit 1
}
cp -p "$VAULT" "$VAULT.before-key-file"
cp --no-preserve=mode "$TMP/vault.kdbx" "$VAULT.new" && chmod --reference="$VAULT" "$VAULT.new"
mv -f "$VAULT.new" "$VAULT"
echo "Done: '$TITLE' is in the vault, and the file read back from it is identical."
