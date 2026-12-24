#!/usr/bin/env bash
# teatr_backup_copy.sh: new backups arrive, those of 30 days and more go, an
# empty source deletes nothing, and a stale copy is an error that says so. The
# KeePass vault comes along, and a damaged one does not replace the good copy.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/from"/{20261124T033000Z,20261130T033000Z,20261221T033000Z,20261224T100000Z.partial}
echo secret >"$T/from/20261221T033000Z/a.age"
printf '#!/bin/bash\necho "$*" >>"%s/notified"\n' "$T" >"$T/bin/notify-send"
chmod +x "$T/bin/notify-send"
export PATH="$T/bin:$PATH" TEATR_COPY_FROM="$T/from/" TEATR_COPY_DIR="$T/to"
export TEATR_VAULT_FROM="$T/vault.kdbx" TEATR_VAULT_TO="$T/kp/copy.kdbx"
vault() { printf '\x03\xd9\xa2\x9a\x67\xfb\x4b\xb5%s' "$1" >"$T/vault.kdbx"; }
vault one

run() { TEATR_COPY_NOW=$(date -u -d "$1" +%s) ./teatr_backup_copy.sh >"$T/out" 2>&1; }
want() { [[ "$(cd "$T/to" && echo *)" == "$1" ]] || {
	echo "FAIL $2: have $(ls "$T/to")"
	exit 1
}; }
fail() {
	echo "FAIL $*"
	cat "$T/out"
	exit 1
}

run "2026-12-24 12:00" || fail "a fresh copy"
want "20261130T033000Z 20261221T033000Z" "over 30 days and .partial stay out"
[[ $(cat "$T/to/20261221T033000Z/a.age") == secret ]] || fail "content"
[[ $(stat -c %a "$T/to" "$T/to/20261221T033000Z/a.age" | xargs) == "700 600" ]] || fail "private modes"

cmp -s "$T/vault.kdbx" "$T/kp/copy.kdbx" || fail "the vault did not come along"
[[ $(stat -c %a "$T/kp" "$T/kp/copy.kdbx" | xargs) == "700 400" ]] || fail "vault modes"

vault two
run "2026-12-24 12:00" || fail "a changed vault"
[[ $(tail -c 3 "$T/kp/copy.kdbx") == two && $(tail -c 3 "$T/kp/copy.kdbx.previous") == one ]] || fail "new vault and the one before"
run "2026-12-24 12:00" || fail "the same vault again"
[[ $(tail -c 3 "$T/kp/copy.kdbx.previous") == one ]] || fail "an unchanged vault must not push out the one before"

[[ ! -e $T/notified ]] || fail "notified without a reason"
for damage in junk "" gone; do
	printf %s "$damage" >"$T/vault.kdbx"
	[[ $damage != gone ]] || rm "$T/vault.kdbx"
	if run "2026-12-24 12:00"; then fail "must be an error: $damage"; fi
	[[ $(tail -c 3 "$T/kp/copy.kdbx") == two && ! -e $T/kp/copy.kdbx.new ]] || fail "the good copy must stay: $damage"
	grep -q "vault is not reaching" "$T/notified" || fail "no notification: $damage"
	rm "$T/notified"
done
vault two

rm -rf "$T/from"/2*
run "2026-12-25 12:00" || fail "an empty source is no error while the copy is fresh"
want "20261130T033000Z 20261221T033000Z" "an empty source deletes nothing"

rm -rf "$T/from"
[[ ! -e $T/notified ]] || fail "notified without a reason"
if run "2026-12-31 12:00"; then fail "a stale copy must be an error"; fi
want "20261221T033000Z" "old ones go although the desktop is gone"
grep -q "not reaching" "$T/notified" || fail "no notification"
echo "ok teatr_backup_copy"
