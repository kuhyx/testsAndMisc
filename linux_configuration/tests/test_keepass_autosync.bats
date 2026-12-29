#!/usr/bin/env bats
# Tests for features/keepass_autosync.sh: a folder plays the phone (stubbed adb),
# the cloud is file mode, and a vault is a real KDBX 4 frame around plain lines, so
# a cut-off file is as damaged as a real one. No real vault, phone, cloud, window
# or systemd unit is touched.
#
# Run with: bats linux_configuration/tests/test_keepass_autosync.bats

bats_require_minimum_version 1.5.0

setup() {
	REPO_DIR="$(cd -- "$(dirname -- "$BATS_TEST_FILENAME")/.." && pwd)"
	SCRIPT="$REPO_DIR/features/keepass_autosync.sh"
	BIN="$BATS_TEST_TMPDIR/bin"
	export PHONE="$BATS_TEST_TMPDIR/phone" CALLS="$BATS_TEST_TMPDIR/calls"
	mkdir -p "$BIN" "$PHONE" "$BATS_TEST_TMPDIR/vault" "$BATS_TEST_TMPDIR/cloud"
	: >"$CALLS"

	# kdbx: `kdbx make <file> <line>...` and `kdbx show <file>`
	cat >"$BIN/kdbx" <<'STUB'
#!/usr/bin/env python3
import hashlib, struct, sys
if sys.argv[1] == "make":
    head = bytes.fromhex("03d9a29a67fb4bb5") + struct.pack("<HH", 1, 4) + b"\0" + struct.pack("<I", 4) + b"\r\n\r\n"
    body = "\n".join(sys.argv[3:]).encode()
    data = head + hashlib.sha256(head).digest() + bytes(32)
    data += bytes(32) + struct.pack("<I", len(body)) + body + bytes(36)
    open(sys.argv[2], "wb").write(data)
else:
    data = open(sys.argv[2], "rb").read()
    print(data[21 + 64 + 36 : -36].decode())
STUB
	cat >"$BIN/adb" <<'STUB'
#!/bin/bash
echo "adb $*" >>"$CALLS"
shift 2
here() { sed "s#/sdcard/Documents#$PHONE#g" <<<"$1"; }
case "$1" in
get-state) [[ -n "${NO_PHONE:-}" ]] && exit 1; echo device ;;
pull) cp "$(here "$2")" "$3" ;;
push) cp "$2" "$(here "$3")" ;;
shell)
	case "$2" in
	dumpsys*) echo "topResumedActivity=${ON_SCREEN:-launcher}" ;;
	*) sh -c "$(here "$2")" ;;
	esac
	;;
esac
STUB
	cat >"$BIN/keepassxc-cli" <<'STUB'
#!/bin/bash
cmd="$1"; shift
[[ "$1" == --same-credentials ]] && shift
read -r pw
[[ "$pw" == pw ]] || exit 1
[[ "$cmd" == ls ]] && exit 0
mapfile -t lines < <({ kdbx show "$1"; kdbx show "$2"; } | sort -u)
kdbx make "$1" "${lines[@]}"
printf '\tAdded: x\n'
STUB
	cat >"$BIN/zenity" <<'STUB'
#!/bin/bash
echo "zenity $*" >>"$CALLS"
[[ "$1" == --forms ]] || exit 0
n="$(grep -c 'zenity --forms' "$CALLS")"
answer="$(cut -d, -f"$n" <<<"$ANSWERS")"
[[ -n "$answer" ]] && echo "$answer"
STUB
	printf '#!/bin/bash\n[[ -n "${GUI:-}" ]]\n' >"$BIN/pgrep"
	printf '#!/bin/bash\n[[ "${GUI:-}" == locked ]]\n' >"$BIN/xdotool"
	printf '#!/bin/bash\necho "${IDLE:-0}"\n' >"$BIN/xprintidle"
	printf '#!/bin/bash\n[[ -n "${GAME:-}" ]] && echo "0x1 FULLSCREEN"; exit 0\n' >"$BIN/xprop"
	printf '#!/bin/bash\necho "systemd-run $*" >>"$CALLS"\n' >"$BIN/systemd-run"
	printf '#!/bin/bash\n[[ -n "${MOBILE:-}" ]] && echo "wlan0 DOWN" || echo "wlan0 UP 192.0.2.7/24"\n' >"$BIN/ip"
	printf '#!/bin/bash\n[[ "$1" == +%%s && -n "${NOW:-}" ]] && echo "$NOW" || exec /usr/bin/date "$@"\n' >"$BIN/date"
	chmod +x "$BIN"/*
	export PATH="$BIN:$PATH"

	PC="$BATS_TEST_TMPDIR/vault/Passwords.kdbx"
	CLOUD="$BATS_TEST_TMPDIR/cloud/Passwords.kdbx"
	PHONE_DB="$PHONE/Passwords.kdbx"
	export KP_SYNC_CONFIG="$BATS_TEST_TMPDIR/config.env" KP_STATE_DIR="$BATS_TEST_TMPDIR/state" KP_SETTLE=0
	printf 'LOCAL_DB=%s\nREMOTE_MODE=file\nREMOTE_FILE=%s\n' "$PC" "$CLOUD" >"$KP_SYNC_CONFIG"
	kdbx make "$PC" old
	cp "$PC" "$CLOUD"
	cp "$PC" "$PHONE_DB"
	sync # remembers that all three were equal
}

sync() { run bash "$SCRIPT"; [ "$status" -eq 0 ]; }
everywhere() { # every copy holds exactly these lines
	local want file
	want="$(printf '%s\n' "$@")"
	for file in "$PC" "$CLOUD" "$PHONE_DB"; do [ "$(kdbx show "$file")" = "$want" ]; done
}
asked() { grep -q -- '--unit=keepass-merge' "$CALLS"; }

@test "a password saved on the PC reaches the cloud and the phone" {
	kdbx make "$PC" old pc
	sync
	everywhere old pc
	run ! asked
}

@test "a password saved on the phone reaches the PC and the cloud, and the old vault is kept" {
	kdbx make "$PHONE_DB" old phone
	sync
	everywhere old phone
	[ "$(kdbx show "$BATS_TEST_TMPDIR"/vault/.backup_*_auto/PC.kdbx)" = old ]
}

@test "a password saved on another computer comes in through the cloud" {
	kdbx make "$CLOUD" old laptop
	sync
	everywhere old laptop
}

@test "a phone that was away gets the new vault instead of bringing the old one back" {
	kdbx make "$PC" old pc
	NO_PHONE=1 sync
	[ "$(kdbx show "$PHONE_DB")" = old ]
	sync
	everywhere old pc
	run ! asked
}

@test "a phone on mobile data is asked once in a quarter of an hour" {
	MOBILE=1 NOW=900000 sync
	: >"$CALLS"
	kdbx make "$PHONE_DB" old phone
	MOBILE=1 NOW=900899 sync
	run ! grep -q "^adb" "$CALLS"
	[ "$(kdbx show "$PC")" = old ]
	MOBILE=1 NOW=900900 sync
	everywhere old phone
}

@test "a password saved on the PC reaches a phone on mobile data at once" {
	MOBILE=1 NOW=900000 sync
	kdbx make "$PC" old pc
	MOBILE=1 NOW=900120 sync
	everywhere old pc
}

@test "a phone on Wi-Fi is asked each time" {
	NOW=900000 sync
	kdbx make "$PHONE_DB" old phone
	NOW=900120 sync
	everywhere old phone
}

@test "nothing changed: nothing is written" {
	: >"$CALLS"
	sync
	run ! grep -qE ' push | pull ' "$CALLS"
	run ! ls -d "$BATS_TEST_TMPDIR"/vault/.backup_*
}

@test "changes on both sides are never overwritten: a window asks once" {
	kdbx make "$PC" old pc
	NO_PHONE=1 sync
	kdbx make "$PHONE_DB" old phone
	sync # seen for the first time
	run ! asked
	sync
	asked
	[ "$(kdbx show "$PC")" = "$(printf 'old\npc')" ]
	[ "$(kdbx show "$PHONE_DB")" = "$(printf 'old\nphone')" ]
	: >"$CALLS"
	sync # the window is there, or he closed it: no second one within the hour
	run ! asked
}

@test "the window waits for a game and for KeePassXC" {
	kdbx make "$PC" old pc
	kdbx make "$CLOUD" old laptop
	sync
	GAME=1 sync
	GUI=open sync
	run ! asked
	sync
	asked
}

@test "--merge keeps what both sides added, after a wrong password too" {
	kdbx make "$PC" old pc
	kdbx make "$CLOUD" old laptop
	kdbx make "$PHONE_DB" old phone
	ANSWERS=wrong,pw run bash "$SCRIPT" --merge
	[ "$status" -eq 0 ]
	everywhere laptop old pc phone
	grep -q 'That password does not open' "$CALLS"
	: >"$CALLS"
	sync
	run ! asked
}

@test "a closed password window changes nothing" {
	kdbx make "$PC" old pc
	kdbx make "$PHONE_DB" old phone
	ANSWERS= run bash "$SCRIPT" --merge
	[ "$status" -eq 0 ]
	[ "$(kdbx show "$PC")" = "$(printf 'old\npc')" ]
	[ "$(kdbx show "$PHONE_DB")" = "$(printf 'old\nphone')" ]
}

@test "the vault is not replaced while KeePassXC may hold an open edit" {
	kdbx make "$PHONE_DB" old phone
	GUI=open sync
	[ "$(kdbx show "$PC")" = old ]
	GUI=locked sync
	everywhere old phone
}

@test "an unlocked KeePassXC nobody uses does not block the sync" {
	kdbx make "$PHONE_DB" old phone
	GUI=open IDLE=600000 sync
	everywhere old phone
}

@test "a save in an open KeePassXC is still published" {
	kdbx make "$PC" old pc
	GUI=open sync
	everywhere old pc
}

@test "the phone's copy is not replaced while KeePassDX is on its screen" {
	kdbx make "$PC" old pc
	ON_SCREEN=com.kunzisoft.keepass.libre sync
	[ "$(kdbx show "$PHONE_DB")" = old ]
	[ "$(kdbx show "$CLOUD")" = "$(printf 'old\npc')" ]
	sync
	everywhere old pc
}

@test "a half-written copy never replaces a complete one, and is repaired" {
	kdbx make "$PC" old
	head -c 90 "$PC" >"$PHONE_DB"
	sync # it may still be being written
	[ "$(stat -c %s "$PHONE_DB")" -eq 90 ]
	sync
	everywhere old
	[ "$(stat -c %s "$BATS_TEST_TMPDIR"/vault/.backup_*_auto/phone-damaged.kdbx)" -eq 90 ]
}

@test "a damaged or deleted vault on the PC comes back" {
	head -c 90 "$CLOUD" >"$PC"
	sync
	sync
	everywhere old
	rm "$PC"
	sync
	sync
	everywhere old
}

@test "a deleted phone copy comes back" {
	rm "$PHONE_DB"
	sync
	sync
	everywhere old
}

@test "without any memory two different vaults are a conflict, not a copy" {
	rm -r "$KP_STATE_DIR"
	kdbx make "$PC" old pc
	sync
	sync
	asked
	[ "$(kdbx show "$CLOUD")" = old ]
}

@test "an unreachable cloud and phone are a silent success" {
	sed -i 's/^REMOTE_MODE=.*/REMOTE_MODE=webdav\nREMOTE_URL=x\nDUFS_USER=u/' "$KP_SYNC_CONFIG"
	printf '#!/bin/bash\nexit 7\n' >"$BIN/curl"
	chmod +x "$BIN/curl"
	kdbx make "$PC" old pc
	KP_DUFS_PW=x NO_PHONE=1 sync
	[ "$(kdbx show "$PC")" = "$(printf 'old\npc')" ]
}
