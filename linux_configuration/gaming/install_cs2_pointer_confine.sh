#!/bin/bash
# Install the user service that keeps the mouse on CS2's monitor while CS2 is
# focused (see cs2_pointer_confine.py). Run it as the user, not as root.
# What it did: journalctl --user -u cs2-pointer-confine
# Undo: systemctl --user disable --now cs2-pointer-confine.service
set -euo pipefail

src="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/cs2_pointer_confine.py"
units="$HOME/.config/systemd/user"
mkdir -p "$units"
cat >"$units/cs2-pointer-confine.service" <<UNIT
[Unit]
Description=Keep the mouse on CS2's monitor while CS2 is focused
After=graphical-session.target

[Service]
ExecStart=/usr/bin/python3 $src
Environment=DISPLAY=:0
Environment=XAUTHORITY=%h/.Xauthority
Restart=always
RestartSec=5s

[Install]
WantedBy=graphical-session.target
UNIT
systemctl --user daemon-reload
systemctl --user enable cs2-pointer-confine.service
systemctl --user restart cs2-pointer-confine.service
