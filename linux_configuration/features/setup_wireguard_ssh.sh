#!/bin/bash
# Self-hosted WireGuard VPN + hardened SSH for remote terminal access from
# Android, working across different networks (no relay, no third-party
# coordination server -- point-to-point WireGuard via a port-forwarded UDP
# port and DuckDNS for the dynamic public IP).
#
# Usage:
#   sudo ./setup_wireguard_ssh.sh setup             - full first-time setup
#   sudo ./setup_wireguard_ssh.sh add-peer <name>    - provision a new phone/laptop
#   sudo ./setup_wireguard_ssh.sh add-psk <name> [user@host] - quantum-safe key for an existing peer
#   ./setup_wireguard_ssh.sh status                 - show current state
#   sudo ./setup_wireguard_ssh.sh revoke <name>      - remove a peer
#   ./setup_wireguard_ssh.sh help

set -euo pipefail

SCRIPT_DIR="$(dirname "$(readlink -f "$0")")"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"

readonly WG_IFACE="wg0"
readonly WG_PORT="51820"
readonly WG_SUBNET="10.8.0.0/24"
readonly WG_SERVER_IP="10.8.0.1"
readonly WG_DIR="/etc/wireguard"
readonly WG_CONF="${WG_DIR}/${WG_IFACE}.conf"
readonly WG_CLIENTS_DIR="${WG_DIR}/clients"
readonly NFT_CONF="/etc/nftables.conf"
readonly SSHD_DROPIN="/etc/ssh/sshd_config.d/10-wireguard-only.conf"
readonly DUCKDNS_DIR="/opt/duckdns"
readonly CONFIG_FILE="${SCRIPT_DIR}/.wireguard_ssh.conf"

# Load saved config (DuckDNS domain/token, LAN subnet override) if present.
if [[ -f $CONFIG_FILE ]]; then
	# shellcheck source=/dev/null
	source "$CONFIG_FILE"
fi
DUCKDNS_DOMAIN="${DUCKDNS_DOMAIN:-}"
DUCKDNS_TOKEN="${DUCKDNS_TOKEN:-}"
LAN_SUBNET="${LAN_SUBNET:-}"
export ALLOW_WEB="${ALLOW_WEB:-false}"
export ALLOW_DNS="${ALLOW_DNS:-false}"
export ALLOW_HOMEASSISTANT="${ALLOW_HOMEASSISTANT:-false}"
export ALLOW_DOT="${ALLOW_DOT:-false}"
export ALLOW_WORKOUT_POKE="${ALLOW_WORKOUT_POKE:-false}"
export ALLOW_CS2_COACH="${ALLOW_CS2_COACH:-false}"
export ALLOW_TUNEDECK_ENCODER="${ALLOW_TUNEDECK_ENCODER:-false}"
export ALLOW_LAN_GATEWAY="${ALLOW_LAN_GATEWAY:-false}"

die() {
	log_error "$1"
	exit 1
}

save_config() {
	cat >"$CONFIG_FILE" <<EOF
DUCKDNS_DOMAIN="${DUCKDNS_DOMAIN}"
DUCKDNS_TOKEN="${DUCKDNS_TOKEN}"
LAN_SUBNET="${LAN_SUBNET}"
ALLOW_WEB="${ALLOW_WEB}"
ALLOW_DNS="${ALLOW_DNS}"
ALLOW_HOMEASSISTANT="${ALLOW_HOMEASSISTANT}"
ALLOW_DOT="${ALLOW_DOT}"
ALLOW_WORKOUT_POKE="${ALLOW_WORKOUT_POKE}"
ALLOW_CS2_COACH="${ALLOW_CS2_COACH}"
ALLOW_TUNEDECK_ENCODER="${ALLOW_TUNEDECK_ENCODER}"
ALLOW_LAN_GATEWAY="${ALLOW_LAN_GATEWAY}"
EOF
	chmod 600 "$CONFIG_FILE"
}

detect_lan_subnet() {
	if [[ -n $LAN_SUBNET ]]; then
		return 0
	fi
	local lan_ip
	lan_ip=$(ip route get 1.1.1.1 2>/dev/null | awk '{print $7; exit}')
	if [[ -z $lan_ip ]]; then
		die "Could not auto-detect LAN IP. Set LAN_SUBNET=192.168.x.0/24 and re-run."
	fi
	LAN_SUBNET="${lan_ip%.*}.0/24"
	log_info "Detected LAN subnet: $LAN_SUBNET"
	save_config
}

install_dependencies() {
	log_info "Installing dependencies (wireguard-tools, qrencode, nftables, openssh)..."
	install_missing_pacman_packages wireguard-tools qrencode nftables openssh
}

# shellcheck source=lib/wg_keys.sh
source "$SCRIPT_DIR/lib/wg_keys.sh"
# shellcheck source=lib/wg_gateway.sh
source "$SCRIPT_DIR/lib/wg_gateway.sh"
# shellcheck source=lib/wg_firewall.sh
source "$SCRIPT_DIR/lib/wg_firewall.sh"
# shellcheck source=lib/wg_sshd.sh
source "$SCRIPT_DIR/lib/wg_sshd.sh"
# shellcheck source=lib/wg_peers.sh
source "$SCRIPT_DIR/lib/wg_peers.sh"
# shellcheck source=lib/wg_verify_units.sh
source "$SCRIPT_DIR/lib/wg_verify_units.sh"

main() {
	local cmd="${1:-help}"

	# Forward the FULL original argv to require_root before shifting anything
	# off -- exec sudo "$0" "$@" inside require_root must re-launch with the
	# subcommand still present, or sudo would silently run with no args.
	case "$cmd" in
	setup | add-peer | add-psk | revoke | allow-web | allow-dns | allow-homeassistant | allow-dot | allow-workout-poke | allow-cs2-coach | allow-tunedeck-encoder | allow-lan-gateway | deny-lan-gateway | verify | install-verify)
		require_root "$@"
		;;
	esac

	shift || true
	case "$cmd" in
	setup)
		install_dependencies
		generate_server_keys
		write_wg0_conf
		enable_wg_service
		write_nftables_ruleset
		verify_nftables_then_apply
		install_verify_units
		harden_sshd
		setup_duckdns
		print_router_instructions
		print_android_instructions
		log_ok "Setup complete. Run 'add-peer <name>' to provision your phone."
		;;
	add-peer)
		add_phone_peer "${1:-}"
		print_android_instructions
		;;
	add-psk)
		add_peer_psk "$@"
		;;
	allow-web)
		allow_web
		# Re-armed on every apply: this is the command that regenerates
		# /etc/nftables.conf, so it is exactly when the drift check must
		# exist. Leaving it to a separate step people must remember is the
		# gap that let the same outage happen twice.
		install_verify_units
		;;
	allow-dns)
		allow_dns
		install_verify_units
		;;
	allow-homeassistant)
		allow_homeassistant
		install_verify_units
		;;
	allow-dot)
		allow_dot
		install_verify_units
		;;
	allow-workout-poke)
		allow_workout_poke
		install_verify_units
		;;
	allow-cs2-coach)
		allow_cs2_coach
		install_verify_units
		;;
	allow-tunedeck-encoder)
		allow_tunedeck_encoder
		install_verify_units
		;;
	allow-lan-gateway)
		allow_lan_gateway
		install_verify_units
		;;
	deny-lan-gateway)
		deny_lan_gateway
		install_verify_units
		;;
	verify)
		verify_nft
		;;
	install-verify)
		install_verify_units
		;;
	status)
		status_cmd
		;;
	revoke)
		revoke_peer "${1:-}"
		;;
	help | -h | --help)
		usage
		;;
	*)
		log_error "Unknown command: $cmd"
		usage
		exit 1
		;;
	esac
}

main "$@"
