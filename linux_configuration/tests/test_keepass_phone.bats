#!/usr/bin/env bats
# Tests for features/keepass_phone.sh: a folder plays the phone (stubbed adb), a
# text file plays a vault (line 1 = its password, the rest = entries), and the
# cloud is keepass_sync.sh's file mode. No real vault, phone or server is touched.
#
# Run with: bats linux_configuration/tests/test_keepass_phone.bats

bats_require_minimum_version 1.5.0

setup() {
	REPO_DIR="$(cd -- "$(dirname -- "$BATS_TEST_FILENAME")/.." && pwd)"
	SCRIPT="$REPO_DIR/features/keepass_phone.sh"
	BIN="$BATS_TEST_TMPDIR/bin"
	export PHONE="$BATS_TEST_TMPDIR/phone" CALLS="$BATS_TEST_TMPDIR/calls"
	mkdir -p "$BIN" "$PHONE" "$BATS_TEST_TMPDIR/vault" "$BATS_TEST_TMPDIR/cloud"
	: >"$CALLS"
	cat >"$BIN/adb" <<'STUB'
#!/bin/bash
echo "adb $*" >>"$CALLS"
shift 2
case "$1" in
get-state) [[ -n "${NO_PHONE:-}" ]] && exit 1; echo device ;;
pull) cp "$PHONE/$(basename "$2")" "$3"; [[ -n "${EDIT_DURING:-}" ]] && echo late >>"$PHONE/Passwords.kdbx"; exit 0 ;;
push) cp "$2" "$PHONE/$(basename "$3")" ;;
shell) [[ "$2" == sha256sum* && -f "$PHONE/Passwords.kdbx" ]] && sha256sum "$PHONE/Passwords.kdbx"; exit 0 ;;
esac
STUB
	cat >"$BIN/keepassxc-cli" <<'STUB'
#!/bin/bash
cmd="$1"; shift
[[ "$1" == --same-credentials ]] && { shift; same=1; }
read -r one
[[ "$one" == "$(head -1 "$1")" ]] || exit 1
[[ "$cmd" == ls ]] && exit 0
[[ -n "${same:-}" ]] && two="$one" || read -r two
[[ "$two" == "$(head -1 "$2")" && -z "${MERGE_FAILS:-}" ]] || exit 1
{ echo "$one"; { tail -n +2 "$1"; tail -n +2 "$2"; } | sort -u; } >"$1.new"
mv "$1.new" "$1"
printf '\tAdded: x\n'
STUB
	printf '#!/bin/bash\n[[ -n "${GUI_OPEN:-}" ]]\n' >"$BIN/pgrep"
	printf '#!/bin/bash\nexit 1\n' >"$BIN/xdotool"
	printf '#!/bin/bash\necho 0\n' >"$BIN/xprintidle"
	chmod +x "$BIN"/*
	export PATH="$BIN:$PATH"
	PC="$BATS_TEST_TMPDIR/vault/Passwords.kdbx"
	CLOUD="$BATS_TEST_TMPDIR/cloud/Passwords.kdbx"
	printf 'pw\npc\n' >"$PC"
	printf 'pw\ncloud\n' >"$CLOUD"
	printf 'pw\nphone\n' >"$PHONE/Passwords.kdbx"
	export KP_SYNC_CONFIG="$BATS_TEST_TMPDIR/config.env" KP_STATE_DIR="$BATS_TEST_TMPDIR/state"
	printf 'LOCAL_DB=%s\nREMOTE_MODE=file\nREMOTE_FILE=%s\n' "$PC" "$CLOUD" >"$KP_SYNC_CONFIG"
	export KP_MASTER_PW=pw
}

assert_untouched() {
	[ "$(cat "$PC")" = "$(printf 'pw\npc')" ]
	run ! grep -q ' push ' "$CALLS"
}

@test "phone, PC and cloud all end up with every entry, and both old files are kept" {
	run bash "$SCRIPT"
	[ "$status" -eq 0 ]
	want="$(printf 'pw\ncloud\npc\nphone')"
	[ "$(cat "$PC")" = "$want" ]
	[ "$(cat "$CLOUD")" = "$want" ]
	[ "$(cat "$PHONE/Passwords.kdbx")" = "$want" ]
	grep -qx phone "$BATS_TEST_TMPDIR"/vault/.backup_*_phone/phone.kdbx
	grep -qx pc "$BATS_TEST_TMPDIR"/vault/.backup_*_phone/PC.kdbx
	run ! grep -q 'am start' "$CALLS"
}

@test "--open shows the vault in KeePassDX" {
	run bash "$SCRIPT" --open
	[ "$status" -eq 0 ]
	grep -q 'am start.*com.kunzisoft.keepass.libre' "$CALLS"
}

@test "a phone copy with another password is merged and gets the PC's password" {
	printf 'other\nphone\n' >"$PHONE/Passwords.kdbx"
	run bash "$SCRIPT" <<<other
	[ "$status" -eq 0 ]
	[ "$(cat "$PHONE/Passwords.kdbx")" = "$(printf 'pw\ncloud\npc\nphone')" ]
}

@test "a wrong phone password changes nothing" {
	printf 'other\nphone\n' >"$PHONE/Passwords.kdbx"
	run bash "$SCRIPT" <<<wrong
	[ "$status" -eq 1 ]
	assert_untouched
}

@test "a wrong master password changes nothing" {
	KP_MASTER_PW=nope run bash "$SCRIPT"
	[ "$status" -eq 1 ]
	assert_untouched
}

@test "a failed merge changes nothing" {
	MERGE_FAILS=1 run bash "$SCRIPT"
	[ "$status" -eq 1 ]
	assert_untouched
}

@test "an edit on the phone during the merge is not overwritten" {
	EDIT_DURING=1 run bash "$SCRIPT"
	[ "$status" -eq 1 ]
	[[ "$output" == *"changed meanwhile"* ]]
	grep -qx late "$PHONE/Passwords.kdbx"
}

@test "a phone without a vault gets one" {
	rm "$PHONE/Passwords.kdbx"
	run bash "$SCRIPT"
	[ "$status" -eq 0 ]
	[ "$(cat "$PHONE/Passwords.kdbx")" = "$(printf 'pw\ncloud\npc')" ]
}

@test "an open KeePassXC stops it before anything is read" {
	GUI_OPEN=1 run bash "$SCRIPT"
	[ "$status" -eq 1 ]
	assert_untouched
}

@test "without a phone it is a silent success" {
	NO_PHONE=1 run bash "$SCRIPT"
	[ "$status" -eq 0 ]
	assert_untouched
}
