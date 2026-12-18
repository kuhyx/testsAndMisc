#!/bin/sh
# One-time login test: runs only on a non-mainline kernel, then removes its autostart entry.
case "$(uname -r)" in *mainline*) exit 0 ;; esac
rm -f "$HOME/.config/autostart/vg28-audio-test-once.desktop"
notify-send -t 15000 "Audio test in 20 s" "Put the headphones on (plugged into the ASUS)"
sleep 20
"$HOME/.local/bin/vg28-audio-test" >/tmp/vg28-audio-test.log 2>&1
