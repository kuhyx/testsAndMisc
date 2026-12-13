#!/bin/bash
# Install the per-minute user timer that reaps orphaned flutter_tester
# processes (see reap_orphan_flutter_testers.sh).
set -euo pipefail

src="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/reap_orphan_flutter_testers.sh"
units="$HOME/.config/systemd/user"
mkdir -p "$units"
cat >"$units/reap-orphan-flutter-testers.service" <<UNIT
[Unit]
Description=Kill flutter_tester processes whose flutter test parent died

[Service]
Type=oneshot
ExecStart=/bin/bash $src
UNIT
cat >"$units/reap-orphan-flutter-testers.timer" <<'UNIT'
[Unit]
Description=Reap orphaned flutter_tester processes every minute

[Timer]
OnBootSec=2min
OnUnitActiveSec=1min
AccuracySec=10s

[Install]
WantedBy=timers.target
UNIT
systemctl --user daemon-reload
systemctl --user enable --now reap-orphan-flutter-testers.timer
systemctl --user start reap-orphan-flutter-testers.service
