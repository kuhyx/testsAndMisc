#!/bin/bash
# Pin known monitors' EDIDs on nouveau DisplayPort outputs (Claude for kuhy, 2026-12-06).
#
# Why: on the RTX 3090 with nouveau + GSP firmware, every EDID read over DisplayPort ends with
# an empty I2C "stop" message that the GSP firmware rejects. Each screen check (boot, login,
# xrandr, apps asking which screens exist) logged 4 pairs of
#   gsp: ... ctrl cmd:0x00731341 failed: 0x0000ffff
#   [drm] *ERROR* DP-1: invalid native reply 0x03
# The reads themselves succeed; it's a nouveau bug with no upstream fix yet (kernel 7.3).
# Two steps stop all of it: a pinned EDID (debugfs edid_override) makes the kernel skip the
# read, and forcing the output "on" skips the "is anything at the EDID address" ping that
# comes before it. While forced, routine screen checks don't ask the monitor at all.
# Unplugging still works: the monitor's hotplug signal makes udev run this again, and every
# run starts with "detect", which drops the force and the pin and checks the port for real.
#
# Safe by construction: it re-reads each connected nouveau DP monitor first and pins only an
# exact byte match with a file in /etc/nouveau-edid/. A different monitor, GPU or driver
# matches nothing and is left alone. Runs at boot and on every monitor hotplug (udev).
#
# Pin only, never force (1 error pair per check, unplug noticed by the kernel itself):
#                 sudo touch /etc/nouveau-edid/no-force && sudo systemctl start nouveau-edid-pin
# Add a monitor:  sudo cp /sys/class/drm/card0-DP-1/edid /etc/nouveau-edid/<name>.bin
# Remove:         sudo rm /etc/nouveau-edid/<name>.bin && sudo systemctl start nouveau-edid-pin
# Uninstall:      see /etc/nouveau-edid/README
# Source: testsAndMisc linux_configuration/fixes/nouveau_edid_pin.sh (MIT, see the repo LICENSE),
# installed as /usr/local/bin/nouveau-edid-pin: sudo install -m755 nouveau_edid_pin.sh /usr/local/bin/nouveau-edid-pin
# No -e on purpose: one port's failed sysfs/debugfs write must not stop the other ports or the state file.
set -uo pipefail

EDID_DIR="${NEP_EDID_DIR:-/etc/nouveau-edid}"
SYSFS="${NEP_SYSFS:-/sys/class/drm}"
DEBUGFS="${NEP_DEBUGFS:-/sys/kernel/debug/dri}"

log() { echo "nouveau-edid-pin: $*"; }

pin_connector() {
	local c="$1" conn card name ov saved match=""
	conn=${c##*/}    # card0-DP-1
	card=${conn%%-*} # card0
	name=${conn#*-}  # DP-1
	ov="$DEBUGFS/${card#card}/$name/edid_override"
	[[ -w $ov ]] || {
		log "$name: no $ov, skipped"
		return 0
	}

	# Drop any old pin and force, and read the monitor itself, so a swapped or unplugged
	# monitor is never pinned wrong ("detect" also ends a forced "on").
	printf reset >"$ov"
	echo detect >"$c/status" 2>/dev/null || true
	[[ $(cat "$c/status") == connected ]] || {
		log "$name: not connected"
		return 0
	}

	for saved in "$EDID_DIR"/*.bin; do
		[[ -f $saved ]] || continue
		# Through a pipe: sysfs reports no real size for edid, which can make cmp say "differ".
		if cat "$c/edid" | cmp -s - "$saved"; then
			match=$saved
			break
		fi
	done
	if [[ -z $match ]]; then
		log "$name: monitor matches no file in $EDID_DIR, not pinned"
		return 0
	fi
	cat "$match" >"$ov"
	if [[ -e $EDID_DIR/no-force ]]; then
		log "$name: pinned ${match##*/} (not forced: $EDID_DIR/no-force exists)"
		return 0
	fi
	echo on >"$c/status"
	log "$name: pinned ${match##*/} and forced on"
}

for c in "$SYSFS"/card[0-9]*-DP-[0-9]*; do
	[[ -e $c/status ]] || continue
	# $c/device is the card (card0); the card's device is the GPU, which has the driver.
	[[ $(basename "$(readlink -f "$c/device/device/driver")") == nouveau ]] || continue
	# Right after the driver loads a port can still be "unknown": have it checked once.
	[[ $(cat "$c/status") == unknown ]] && { echo detect >"$c/status" 2>/dev/null || true; }
	# A forced port reads "connected" even when unplugged; pin_connector re-checks it for real.
	if [[ $(cat "$c/status") != connected ]]; then
		# Unplugged: drop any pin at once (no probe needed), so the next monitor on this
		# port is read for real even if the display server probes before we run again.
		ov="$DEBUGFS/$(basename "$c" | sed -E 's/^card([0-9]+)-(.*)$/\1\/\2/')/edid_override"
		[[ -w $ov ]] && printf reset >"$ov"
		continue
	fi
	pin_connector "$c"
done

# A DP monitor that just came back can leave the OTHER screens showing the wrong picture
# (2026-12-06: HDMI mirrored the 4K at the wrong size while X, i3 and the kernel all said
# otherwise). The broken state can't be seen from software, so after every DP plug-in we
# re-set the other outputs in the logged-in X session, 5 s later so X has settled first.
# The first run after boot only records the state (X isn't up yet).
STATE="${NEP_STATE:-/run/nouveau-edid-pin.connected}"
now=$(for c in "$SYSFS"/card[0-9]*-DP-[0-9]*; do
	[[ $(cat "$c/status" 2>/dev/null) == connected ]] && echo "${c##*/card[0-9]-}"
done)
if [[ -f $STATE ]]; then
	for name in $now; do
		grep -qx "$name" "$STATE" && continue
		user=$(stat -c %U /tmp/.X11-unix/X0 2>/dev/null)
		[[ -z $user || $user == root ]] && user=$(loginctl list-sessions --no-legend 2>/dev/null | awk 'NF {print $3; exit}')
		if [[ -n $user ]] && systemd-run --quiet --uid="$user" --on-active=5 \
			--setenv=DISPLAY=:0 --setenv=XAUTHORITY="$(getent passwd "$user" | cut -d: -f6)/.Xauthority" \
			/usr/local/bin/x-output-refresh "$name"; then
			log "$name: plugged in; other screens get re-set in 5 s (x-output-refresh, as $user)"
		fi
	done
fi
printf '%s\n' "$now" >"$STATE"
exit 0
