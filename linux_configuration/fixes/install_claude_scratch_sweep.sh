#!/bin/bash
# Install the daily user timer that deletes big unused folders from
# ~/data/claude-scratch (see claude_scratch_sweep.py). Run it as the user, not
# as root. What it did: journalctl --user -u claude-scratch-sweep
set -euo pipefail

src="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/claude_scratch_sweep.py"
units="$HOME/.config/systemd/user"
mkdir -p "$units"
cat >"$units/claude-scratch-sweep.service" <<UNIT
[Unit]
Description=Delete big folders from ~/data/claude-scratch that nobody changed for 7 days

[Service]
Type=oneshot
ExecStart=/usr/bin/python3 $src %h/data/claude-scratch
Nice=19
IOSchedulingClass=idle
TimeoutStartSec=2h
UNIT
cat >"$units/claude-scratch-sweep.timer" <<'UNIT'
[Unit]
Description=Clean ~/data/claude-scratch every day

[Timer]
OnCalendar=*-*-* 05:20
Persistent=true
RandomizedDelaySec=10min

[Install]
WantedBy=timers.target
UNIT
systemctl --user daemon-reload
systemctl --user enable --now claude-scratch-sweep.timer
