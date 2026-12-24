#!/bin/bash
# Install the half-hourly user timer that deletes unused files from /tmp
# (see tmp_sweep.py). Run it as the user, not as root: it only deletes that
# user's own files. What it did: journalctl --user -u tmp-sweep
set -euo pipefail

src="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/tmp_sweep.py"
units="$HOME/.config/systemd/user"
mkdir -p "$units"
cat >"$units/tmp-sweep.service" <<UNIT
[Unit]
Description=Delete files from /tmp that no program uses and nobody touched for 3 hours

[Service]
Type=oneshot
ExecStart=/usr/bin/python3 $src /tmp
Nice=19
IOSchedulingClass=idle
TimeoutStartSec=5min
UNIT
cat >"$units/tmp-sweep.timer" <<'UNIT'
[Unit]
Description=Clean /tmp (RAM) every half hour

[Timer]
OnBootSec=15min
OnUnitActiveSec=30min
AccuracySec=1min

[Install]
WantedBy=timers.target
UNIT
systemctl --user daemon-reload
systemctl --user enable --now tmp-sweep.timer
systemctl --user start tmp-sweep.service
