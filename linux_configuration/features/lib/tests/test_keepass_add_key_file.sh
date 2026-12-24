#!/usr/bin/env bash
# keepass_add_key_file.sh on a throwaway vault: other entries stay, the file comes
# back identical, a second run is fine, and a wrong password changes nothing.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
command -v keepassxc-cli >/dev/null || {
	echo "skip: no keepassxc-cli"
	exit 0
}

T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export KP_STATE_DIR="$T/state"
V="$T/my vault.kdbx"
printf 'pw\npw\n' | keepassxc-cli db-create -q -p "$V" >/dev/null
printf 'pw\n' | keepassxc-cli add -q "$V" "old entry"
head -c 2000 /dev/urandom | base64 >"$T/key.txt"
back() { printf 'pw\n' | keepassxc-cli attachment-export -q "$1" "my key" key.txt "$T/back" && cmp "$T/key.txt" "$T/back" && rm "$T/back"; }

sum=$(sha256sum <"$V")
if printf 'wrong\n' | ./keepass_add_key_file.sh "$V" "my key" "$T/key.txt" >/dev/null 2>&1; then
	echo "FAIL a wrong password passed"
	exit 1
fi
[[ $(sha256sum <"$V") == "$sum" ]] || { echo "FAIL a wrong password changed the vault" && exit 1; }

printf 'wrong\npw\n' | ./keepass_add_key_file.sh "$V" "my key" "$T/key.txt" "$T/small.kdbx"
back "$V"
back "$T/small.kdbx"
[[ $(printf 'pw\n' | keepassxc-cli ls -q "$V" | sort | xargs) == "my key old entry" ]] || { echo "FAIL entries" && exit 1; }
[[ $(printf 'pw\n' | keepassxc-cli ls -q "$T/small.kdbx" | xargs) == "my key" ]] || { echo "FAIL small vault" && exit 1; }

echo changed >>"$T/key.txt"
printf 'pw\n' | ./keepass_add_key_file.sh "$V" "my key" "$T/key.txt" >/dev/null
back "$V"
echo "ok keepass_add_key_file"
