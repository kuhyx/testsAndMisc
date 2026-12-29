#!/bin/bash
# Regression tests for i3/install.sh.
#
# The 2026-08-23 flatten moved the status scripts to linux_configuration/
# i3blocks and the i3 config to linux_configuration/i3/config, but the
# installer kept `find i3blocks` and `cp -r i3` relative to its own folder.
# From then on it failed on every PC ("cp: cannot stat 'i3'"), and its last
# line (`i3-msg reload`) failed on any PC with no i3 running. A new PC set up
# from a console showed both (run_all.sh in the yoga11e sandbox, 2026-12-22).
#
# The installer runs on a copy of the two folders, with a fake home and stub
# commands, so nothing here touches the real checkout, home or packages.

set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
REPO_DIR=$(cd -- "$SCRIPT_DIR/.." && pwd)

fail() {
	printf 'FAIL: %s\n' "$1" >&2
	exit 1
}

TMP_DIR=$(mktemp -d)
cleanup() { rm -rf "$TMP_DIR"; }
trap cleanup EXIT

# A copy of what the installer reads, laid out as in the repo.
TREE="$TMP_DIR/linux_configuration"
mkdir -p "$TREE"
cp -R "$REPO_DIR/i3" "$REPO_DIR/i3blocks" "$TREE/"

# Stub commands. Each call is one line in $CALLS. I3_RUNNING=1 makes the
# i3-msg stub answer as a running i3 would.
BIN="$TMP_DIR/bin"
CALLS="$TMP_DIR/calls"
mkdir -p "$BIN"
for name in sudo pacman lspci systemctl xdpyinfo xrandr; do
	printf '#!/bin/sh\necho "%s $*" >>"%s"\n' "$name" "$CALLS" >"$BIN/$name"
done
cat >"$BIN/i3-msg" <<EOF
#!/bin/sh
echo "i3-msg \$*" >>"$CALLS"
[ "\${I3_RUNNING:-0}" = 1 ]
EOF
chmod +x "$BIN"/*

# Stands in for the packaged file, so the test does not need xfce4-notifyd.
export NOTIFYD_DBUS_FILE="$TMP_DIR/notifyd.service"
: >"$NOTIFYD_DBUS_FILE"

# install <home> [VAR=value...]: run the copied installer from an unrelated
# folder, as install_core_system.sh does.
install() {
	local home="$1"
	shift
	mkdir -p "$home"
	: >"$CALLS"
	(cd / && env HOME="$home" PATH="$BIN:$PATH" "$@" sh "$TREE/i3/install.sh") >"$TMP_DIR/out" 2>&1
}

# --- a PC with no i3 running: the install passes and does not reload --------
HOME_A="$TMP_DIR/home_a"
install "$HOME_A" I3_RUNNING=0 || fail "exit $? with no i3 running: $(tail -3 "$TMP_DIR/out")"

[[ -f "$HOME_A/.config/i3/config" ]] || fail "no ~/.config/i3/config"
[[ ! -L "$HOME_A/.config/i3/config" ]] || fail "the i3 config is a link (the font edit would land in the repo)"
[[ ! -e "$HOME_A/.config/i3/install.sh" ]] || fail "the installer itself was copied into ~/.config/i3"
grep -q 'font pango:System San Francisco Display, FontAwesome 8' "$HOME_A/.config/i3/config" ||
	fail "the font size is not set in the copied config"

linked=0
for src in "$TREE"/i3blocks/*; do
	[[ -f "$src" ]] || continue
	dst="$HOME_A/.config/i3blocks/$(basename "$src")"
	[[ -L "$dst" ]] || fail "not a link: $dst"
	[[ "$(readlink -f "$dst")" == "$(readlink -f "$src")" ]] || fail "$dst points at $(readlink "$dst")"
	linked=$((linked + 1))
done
((linked > 0)) || fail "no i3blocks file to link (the fixture is empty)"

[[ -f "$HOME_A/.config/systemd/user/xfce4-notifyd.service.d/wait-for-x.conf" ]] ||
	fail "the xfce4-notifyd drop-in is missing"
[[ "$(readlink "$HOME_A/.local/share/dbus-1/services/org.freedesktop.Notifications.service")" == "$NOTIFYD_DBUS_FILE" ]] ||
	fail "Plasma's D-Bus file can still win over xfce4-notifyd"
cmp -s "$REPO_DIR/i3/systemd/i3-session.target" "$HOME_A/.config/systemd/user/i3-session.target" ||
	fail "i3-session.target is missing"
grep -q '^BindsTo=graphical-session.target$' "$HOME_A/.config/systemd/user/i3-session.target" ||
	fail "i3-session.target does not pull graphical-session.target up"
grep -qE '^exec .*systemctl --user start i3-session.target$' "$HOME_A/.config/i3/config" ||
	fail "the i3 config does not start i3-session.target"
# Any more padding is a dead edge in the screen corner (5 rage clicks on Steam's icon there).
grep -qE '^ +tray_padding 0$' "$HOME_A/.config/i3/config" ||
	fail "the last tray icon does not reach the screen corner"
# The user is not kuhy on every PC (EliteBook: kuchy), so no home path is fixed.
! grep -n '/home/' "$HOME_A/.config/i3/config" || fail "the i3 config names a fixed home folder"
grep -q '^i3-msg -t get_version' "$CALLS" || fail "the installer did not ask whether i3 runs"
! grep -q '^i3-msg reload' "$CALLS" || fail "reload was sent with no i3 running"

# --- a running i3 gets one reload ------------------------------------------
HOME_B="$TMP_DIR/home_b"
install "$HOME_B" I3_RUNNING=1 || fail "exit $? with i3 running: $(tail -3 "$TMP_DIR/out")"
[[ "$(grep -c '^i3-msg reload' "$CALLS")" == 1 ]] || fail "a running i3 did not get one reload"

# --- the config in the tree is not edited ----------------------------------
cmp -s "$REPO_DIR/i3/config" "$TREE/i3/config" || fail "the installer changed the config it copies from"

# --- no status scripts next to the installer: loud, not a half install -----
rm -rf "$TREE/i3blocks"
if install "$TMP_DIR/home_c" I3_RUNNING=0; then
	fail "passed with no i3blocks folder"
fi
grep -q 'no i3blocks folder' "$TMP_DIR/out" || fail "no message for the missing i3blocks folder"

printf 'PASS: test_i3_install.sh\n'
