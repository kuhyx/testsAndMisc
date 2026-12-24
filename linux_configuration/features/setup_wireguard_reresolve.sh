#!/bin/bash
# Client side: follow the server when its home IP changes (dynamic DNS).
#
# WireGuard looks the server's name up only once, when the tunnel starts. A new
# IP at the far end sends no signal here, but the kernel does know when a
# handshake gets no answer. It can log that, and this service acts on that line:
# no timer, nothing runs while the tunnel is healthy (kuhy, 2026-12-24).
#
# Usage: sudo ./setup_wireguard_reresolve.sh <interface>
set -euo pipefail

IFACE="${1:?usage: setup_wireguard_reresolve.sh <interface>}"
UNIT_DIR="${UNIT_DIR:-/etc/systemd/system}"
[[ $EUID -eq 0 ]] || {
	echo "run with sudo" >&2
	exit 1
}
[[ -f /etc/wireguard/$IFACE.conf ]] || {
	echo "no /etc/wireguard/$IFACE.conf" >&2
	exit 1
}

# reresolve-dns.sh (wireguard-tools) itself skips peers that answered in the
# last 135 s; the kernel repeats the line every 5 s for as long as it fails.
cat >"$UNIT_DIR/wg-reresolve@.service" <<'UNIT'
[Unit]
Description=Look up the WireGuard server of %i again when a handshake fails
After=wg-quick@%i.service
BindsTo=wg-quick@%i.service

[Service]
ExecStartPre=/bin/sh -c 'echo "module wireguard func wg_expired_retransmit_handshake +p" >/proc/dynamic_debug/control'
ExecStart=/bin/bash -c 'journalctl -kf -n0 -o cat --grep="^wireguard: %i: Handshake for peer .* did not complete" | while read -r _; do /usr/share/wireguard-tools/examples/reresolve-dns/reresolve-dns.sh %i || true; done'
Restart=always
RestartSec=5

[Install]
WantedBy=wg-quick@%i.service
UNIT
systemctl daemon-reload
systemctl enable "wg-reresolve@$IFACE.service"
systemctl restart "wg-reresolve@$IFACE.service"
