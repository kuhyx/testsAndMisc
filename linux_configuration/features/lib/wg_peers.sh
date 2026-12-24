#!/bin/bash
# WireGuard peers: add, revoke, and give an existing one a preshared key.
#
# Sourced by setup_wireguard_ssh.sh; split out to keep wg_sshd.sh under the
# 250-line cap. Sourced rather than run, so it inherits the caller's strict
# mode and the variables defined above the source line.
#
# WireGuard's key exchange (Curve25519) could be broken by a future quantum
# computer, also for traffic recorded today. A preshared key, mixed into every
# handshake, is WireGuard's own protection against that, so every peer gets one.

next_free_wg_ip() {
	local used octet
	used=$(grep -oP 'AllowedIPs\s*=\s*10\.8\.0\.\K[0-9]+' "$WG_CONF" 2>/dev/null || true)
	for ((octet = 2; octet <= 254; octet++)); do
		if ! grep -qx "$octet" <<<"$used"; then
			echo "10.8.0.${octet}"
			return 0
		fi
	done
	die "No free IPs left in ${WG_SUBNET}."
}

add_phone_peer() {
	local name="${1:?usage: add-peer <name>}"
	[[ -f $WG_CONF ]] || die "Run 'setup' first -- ${WG_CONF} does not exist yet."
	[[ -n $DUCKDNS_DOMAIN ]] || die "DuckDNS domain not configured -- run 'setup' first."
	if grep -q "# peer:${name}\$" "$WG_CONF"; then
		die "A peer named '${name}' already exists in ${WG_CONF}. Use 'revoke ${name}' first to replace it."
	fi

	ensure_dir "$WG_CLIENTS_DIR"
	chmod 700 "$WG_CLIENTS_DIR"

	local tmpdir
	tmpdir=$(mktemp -d)
	trap 'rm -rf "$tmpdir"; trap - RETURN' RETURN

	umask 077
	wg genkey | tee "${tmpdir}/priv" | wg pubkey >"${tmpdir}/pub"
	local client_priv client_pub server_pub peer_ip psk
	client_priv=$(<"${tmpdir}/priv")
	client_pub=$(<"${tmpdir}/pub")
	server_pub=$(<"${WG_DIR}/server_public.key")
	peer_ip=$(next_free_wg_ip)

	psk=$(wg genpsk)

	cat >>"$WG_CONF" <<EOF

[Peer] # peer:${name}
PublicKey = ${client_pub}
PresharedKey = ${psk}
AllowedIPs = ${peer_ip}/32
EOF
	if is_service_active "wg-quick@${WG_IFACE}"; then
		wg syncconf "$WG_IFACE" <(wg-quick strip "$WG_IFACE")
	fi

	local client_conf="${WG_CLIENTS_DIR}/${name}.conf"
	cat >"$client_conf" <<EOF
[Interface]
PrivateKey = ${client_priv}
Address = ${peer_ip}/32
# No DNS server here on purpose: AllowedIPs below is scoped to the WireGuard
# subnet only (host-only tunnel), so a DNS server outside that subnet would
# be unreachable through the tunnel -- Android would then have no working
# resolver at all while the tunnel is active, breaking DNS for everything.

[Peer]
PublicKey = ${server_pub}
PresharedKey = ${psk}
Endpoint = ${DUCKDNS_DOMAIN}.duckdns.org:${WG_PORT}
AllowedIPs = ${WG_SUBNET}
PersistentKeepalive = 25
EOF
	chmod 600 "$client_conf"
	log_ok "Phone config written to ${client_conf}"
	log_info "Scan this QR code with the WireGuard Android app:"
	qrencode -t ansiutf8 <"$client_conf"
}

revoke_peer() {
	local name="${1:?usage: revoke <name>}"
	[[ -f $WG_CONF ]] || die "${WG_CONF} does not exist."
	grep -q "# peer:${name}\$" "$WG_CONF" || die "No peer named '${name}' found."

	local tmp
	tmp=$(mktemp)
	trap 'rm -f "$tmp"; trap - RETURN' RETURN
	awk -v marker="# peer:${name}" '
		$0 ~ ("^\\[Peer\\].*" marker "$") { skip = 1; next }
		skip && /^$/ { skip = 0; next }
		skip { next }
		{ print }
	' "$WG_CONF" >"$tmp"
	cat "$tmp" >"$WG_CONF"
	chmod 600 "$WG_CONF"

	if is_service_active "wg-quick@${WG_IFACE}"; then
		wg syncconf "$WG_IFACE" <(wg-quick strip "$WG_IFACE")
	fi
	rm -f "${WG_CLIENTS_DIR}/${name}.conf"
	log_ok "Revoked peer '${name}'."
}

# set_conf_psk FILE PUBLIC-KEY: put $PSK on that peer, replacing an older one.
# The key goes through the environment: arguments show up in `ps`.
set_conf_psk() {
	local tmp
	tmp=$(mktemp)
	PUB="$2" awk '
		/^[[:space:]]*\[/ { mine = 0 }
		mine && /^[[:space:]]*PresharedKey[[:space:]]*=/ { next }
		{ print }
		/^[[:space:]]*PublicKey[[:space:]]*=/ {
			key = $0; sub(/^[^=]*=[[:space:]]*/, "", key); sub(/[[:space:]].*$/, "", key)
			if (key == ENVIRON["PUB"]) { mine = 1; done = 1; print "PresharedKey = " ENVIRON["PSK"] }
		}
		END { exit !done }
	' "$1" >"$tmp" || {
		rm -f "$tmp"
		return 1
	}
	cat "$tmp" >"$1"
	rm -f "$tmp"
}

# The far side of add_peer_psk, run there as root with $PSK and $SERVER_PUB set.
# It puts the old config back by itself when no handshake with the new key
# follows: the machine may be 300 km away with nobody next to it.
client_apply_psk() {
	local conf iface since
	conf=$(grep -lF "$SERVER_PUB" "${WG_DIR:-/etc/wireguard}"/*.conf | head -n 1)
	[[ -n $conf ]] || {
		echo "no tunnel to this server found" >&2
		return 1
	}
	iface=$(basename "$conf" .conf)
	cp -p "$conf" "$conf.before-psk"
	set_conf_psk "$conf" "$SERVER_PUB" || {
		rm -f "$conf.before-psk"
		return 1
	}
	since=$(date +%s)
	systemd-run --quiet --collect --on-active="${PSK_ROLLBACK_S:-300}" bash -c '
		last=$(wg show "$1" latest-handshakes | cut -f2)
		if [[ -s $2.before-psk ]] && ((last <= $3)); then
			cat "$2.before-psk" >"$2"
			wg syncconf "$1" <(wg-quick strip "$1")
		fi
		rm -f "$2.before-psk"' _ "$iface" "$conf" "$since" ||
		{
			cat "$conf.before-psk" >"$conf"
			rm -f "$conf.before-psk"
			return 1
		}
	wg set "$iface" peer "$SERVER_PUB" preshared-key <(printf '%s\n' "$PSK")
}

peer_public_key() {
	awk -v marker="# peer:$1" '
		/^\[/ { mine = (index($0, marker) && substr($0, length($0) - length(marker) + 1) == marker) }
		mine && /^PublicKey/ { print $3; exit }
	' "$WG_CONF"
}

# add_peer_psk NAME [SSH-TARGET]. With a target both ends change together, over
# SSH (itself quantum-safe: ML-KEM), and the running session never drops.
# Without one the updated config is shown as a QR code to scan again.
add_peer_psk() {
	local name="${1:?usage: add-psk <name> [user@host]}" target="${2:-}"
	local PSK SERVER_PUB pub since last=0 client_conf="${WG_CLIENTS_DIR}/${1}.conf"
	[[ -f $WG_CONF ]] || die "${WG_CONF} does not exist."
	pub=$(peer_public_key "$name")
	[[ -n $pub ]] || die "No peer named '${name}' found."
	[[ -n $target || -f $client_conf ]] || die "No ${client_conf}; give the peer's SSH address."
	umask 077
	PSK=$(wg genpsk)
	SERVER_PUB=$(wg show "$WG_IFACE" public-key)
	export PSK

	if [[ -n $target ]]; then
		{
			printf 'set -uo pipefail\nexport PSK=%q SERVER_PUB=%q PSK_ROLLBACK_S=%q\n' "$PSK" "$SERVER_PUB" "${PSK_ROLLBACK_S:-300}"
			declare -f set_conf_psk client_apply_psk
			echo client_apply_psk
		} | sudo -u "$(get_actual_user)" "${WG_SSH:-ssh}" -o BatchMode=yes "$target" sudo -n bash -s ||
			die "Could not set the key on ${target}. Nothing changed here; that side undoes itself."
	fi

	cp -p "$WG_CONF" "$WG_CONF.before-psk"
	set_conf_psk "$WG_CONF" "$pub"
	since=$(date +%s)
	wg set "$WG_IFACE" peer "$pub" preshared-key <(printf '%s\n' "$PSK")

	if [[ -z $target ]]; then
		rm -f "$WG_CONF.before-psk"
		set_conf_psk "$client_conf" "$SERVER_PUB"
		log_ok "Peer '${name}' has a preshared key. It connects again once it scans this:"
		qrencode -t ansiutf8 <"$client_conf"
		return 0
	fi
	log_info "Waiting for a handshake with the new key (WireGuard renews every 2 minutes)..."
	while ((last <= since && $(date +%s) < since + ${PSK_WAIT_S:-200})); do
		sleep 2
		last=$(wg show "$WG_IFACE" latest-handshakes | awk -v p="$pub" '$1 == p { print $2 }')
	done
	if ((last <= since)); then
		cat "$WG_CONF.before-psk" >"$WG_CONF"
		rm -f "$WG_CONF.before-psk"
		wg syncconf "$WG_IFACE" <(wg-quick strip "$WG_IFACE")
		die "No handshake with the new key: this side is back as it was, the other follows within 5 minutes."
	fi
	rm -f "$WG_CONF.before-psk"
	log_ok "Peer '${name}' now uses a preshared key; the tunnel stayed up."
}
