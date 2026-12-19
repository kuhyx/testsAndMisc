#!/bin/bash
# setup_monitor_autoconfig.sh — every monitor at its best mode, automatically.
#
# Installs the monitor-autoconfig systemd user service. It applies the layout
# at login and again whenever a monitor is plugged or unplugged:
#   - each monitor runs its native resolution at the highest refresh rate;
#   - the biggest monitor is primary and leftmost, the others to its right;
#   - an unplugged monitor is switched off so no gap is left;
#   - a rate above the monitor's safe one is verified and stepped down if it
#     is not shown: DisplayPort silently via the link-lock status (needs the
#     udev rule below), HDMI with a click-the-number dialog on that monitor.
# Policy lives in monitor_layout.py; the watcher in monitor_autoconfig.py;
# the "is it really shown" check in monitor_verify.py.
#
# Run as your normal user (never with sudo). Idempotent: rerun after edits.
# Uninstall: systemctl --user disable --now monitor-autoconfig.service

set -euo pipefail

HERE="$(dirname "$(readlink -f "$0")")"
readonly HERE
readonly UNIT=monitor-autoconfig.service
readonly UNIT_DIR="$HOME/.config/systemd/user"
readonly RULE=70-drm-dp-aux-i2c.rules

log() { printf '[monitor-autoconfig] %s\n' "$*"; }
die() {
	printf '[monitor-autoconfig] ERROR: %s\n' "$*" >&2
	exit 1
}

install_deps() {
	local pkg missing=()
	for pkg in python-xlib xorg-xrandr yad xdotool; do
		pacman -Q "$pkg" >/dev/null 2>&1 || missing+=("$pkg")
	done
	if ((${#missing[@]})); then
		log "installing ${missing[*]}"
		sudo pacman -S --needed --noconfirm "${missing[@]}"
	fi
}

install_udev_rule() {
	getent group i2c >/dev/null || sudo groupadd --system i2c
	[[ " $(id -nG) " == *" i2c "* ]] || sudo usermod -aG i2c "$USER"
	if ! cmp -s "$HERE/$RULE" "/etc/udev/rules.d/$RULE"; then
		log "installing /etc/udev/rules.d/$RULE"
		sudo install -m644 "$HERE/$RULE" "/etc/udev/rules.d/$RULE"
		sudo udevadm control --reload
		sudo udevadm trigger --subsystem-match=drm_dp_aux_dev
	fi
}

install_unit() {
	mkdir -p "$UNIT_DIR"
	sed "s|@FEATURES_DIR@|$HERE|" "$HERE/systemd/$UNIT" >"$UNIT_DIR/$UNIT"
	systemctl --user daemon-reload
	systemctl --user enable "$UNIT" >/dev/null
	systemctl --user restart "$UNIT"
}

main() {
	((EUID != 0)) || die "run as your normal user, not root"
	install_deps
	install_udev_rule
	install_unit
	systemctl --user is-active --quiet "$UNIT" || die "$UNIT failed to start"
	log "active; layout now: $(xrandr --listmonitors | tail -n +2 | awk '{print $4}' | paste -sd' ')"
}

main "$@"
