#!/usr/bin/env bash
# Plays a tone to the VG28UQL1A (HDMI) in several formats, one after another, with an on-screen label for each.
# Listen in the headphones and note the number of the first test you hear.
set -u
SINK=alsa_output.pci-0000_01_00.1.hdmi-stereo
CARD=alsa_card.pci-0000_01_00.1
say() {
	echo "$1"
	notify-send -t 6000 "VG28UQL1A audio test" "$1" 2>/dev/null
}
tone() { timeout 6 speaker-test -D pulse -t sine -f 440 -c "${1:-2}" -l 2 >/dev/null 2>&1; }
reset() {
	pw-metadata -n settings 0 clock.force-rate 0 >/dev/null
	pactl set-card-profile "$CARD" output:hdmi-stereo
	pactl set-default-sink "$SINK"
}
trap reset EXIT
for _ in 1 2 3 4 5; do
	pactl list short sinks | grep -q "$SINK" && break
	sleep 1
done
pactl set-default-sink "$SINK"
if [ "${1:-}" = 60hz ]; then
	# some monitors drop HDMI audio at high refresh rates: try 60 Hz, then always switch back to 144 Hz
	trap 'xrandr --output DP-1 --mode 3840x2160 --rate 120.00; reset' EXIT
	say "60 Hz test: the VG28UQL1A screen will blink, then a beep plays for ~10 s"
	xrandr --output DP-1 --mode 3840x2160 --rate 60
	sleep 4
	pactl set-sink-mute "$SINK" 0
	pactl set-sink-volume "$SINK" 100%
	tone 2
	tone 2
	say "Done (back to 144 Hz). Tell Claude: heard / not heard."
	exit 0
fi
pactl set-sink-mute "$SINK" 0
pactl set-sink-volume "$SINK" 100%

say "1/4: stereo, 48 kHz"
tone 2
sleep 1
say "2/4: stereo, 44.1 kHz"
pw-metadata -n settings 0 clock.force-rate 44100 >/dev/null
sleep 1
tone 2
sleep 1
pw-metadata -n settings 0 clock.force-rate 0 >/dev/null
say "3/4: mono, 48 kHz"
tone 1
sleep 1
say "4/4: 'Pro Audio' (raw device), 48 kHz"
pactl set-card-profile "$CARD" pro-audio
sleep 1
PRO=$(pactl list short sinks | awk '/01_00.1.pro-output-3/{print $2}')
[ -n "$PRO" ] && pactl set-default-sink "$PRO" && tone 2
say "Done. Tell Claude the number of the first test you heard (or 'none')."
