#!/bin/bash
# Install the nightly user timer that re-encodes week-old screen recordings to
# small AV1 files (see game_rec_shrink.py). Run it as the user, not as root.
# What it did: journalctl --user -u game-rec-shrink
set -euo pipefail

src="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/game_rec_shrink.py"
units="$HOME/.config/systemd/user"
mkdir -p "$units"
cat >"$units/game-rec-shrink.service" <<UNIT
[Unit]
Description=Re-encode week-old screen recordings to small AV1 files

[Service]
Type=exec
Slice=idle.slice
ExecStart=/usr/bin/python3 $src %h/media/videos
Environment=SVT_LOG=1
Nice=19
CPUWeight=idle
IOSchedulingClass=idle
MemoryMax=6G
UNIT
# CPUWeight=idle on the service alone only ranks it inside app.slice, and all of
# app.slice outranks the builds. A slice beside them takes what they leave.
cat >"$units/idle.slice" <<'UNIT'
[Unit]
Description=Jobs that take only the CPU and disk time nothing else wants

[Slice]
CPUWeight=idle
IOWeight=1
UNIT
cat >"$units/game-rec-shrink.timer" <<'UNIT'
[Unit]
Description=Shrink old screen recordings every night

[Timer]
OnCalendar=*-*-* 03:10
Persistent=true

[Install]
WantedBy=timers.target
UNIT
systemctl --user daemon-reload
systemctl --user enable --now game-rec-shrink.timer
