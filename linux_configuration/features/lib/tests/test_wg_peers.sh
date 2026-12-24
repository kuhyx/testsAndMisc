#!/usr/bin/env bash
# Tests for wg_peers.sh -- preshared keys (WireGuard's protection against a
# future quantum computer) on new and on existing peers.
#
# add-psk changes both ends of a tunnel whose far end may be 300 km away, so
# what matters most is that each end puts its old config back when no handshake
# follows. `wg` and `systemd-run` are fakes; the real thing was run on a network
# namespace tunnel (2026-12-24: 104 pings during the change, none lost).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./features_harness.sh
. "$SCRIPT_DIR/features_harness.sh"

_t_setup_env
trap _t_teardown EXIT

# The globals setup_wireguard_ssh.sh defines above its source line.
WG_IFACE="wg0"
export WG_PORT="51820" WG_SUBNET="10.8.0.0/24" DUCKDNS_DOMAIN="example"
WG_DIR="$TEST_TMPDIR/server"
WG_CONF="$WG_DIR/wg0.conf"
WG_CLIENTS_DIR="$WG_DIR/clients"
CLIENT_DIR="$TEST_TMPDIR/client"
mkdir -p "$WG_DIR" "$CLIENT_DIR"
log_ok() { log "$1"; }
log_info() { log "$1"; }
die() {
	log "$1"
	exit 1
}
ensure_dir() { mkdir -p "$1"; }
is_service_active() { return 1; }
get_actual_user() { id -un; }

fake() {
	{
		echo '#!/usr/bin/env bash'
		cat
	} >"$TEST_TMPDIR/bin/$1"
	chmod +x "$TEST_TMPDIR/bin/$1"
}
export CALLS="$TEST_TMPDIR/calls.log" HANDSHAKE="$TEST_TMPDIR/handshake"
export ROLLBACK="$TEST_TMPDIR/rollback.sh" CLIENT_DIR
fake wg <<'FAKE'
case "$1 ${3:-}" in
"genkey "*) echo CLIENTPRIV ;;
"pubkey "*) cat >/dev/null; echo CLIENTPUB ;;
"genpsk "*) echo NEWPSK ;;
"show public-key") echo SERVERPUB ;;
"show latest-handshakes") printf 'CLIENTPUB\t%s\n' "$(<"$HANDSHAKE")" ;;
"set peer") echo "set $2 $4 psk=$(<"$6")" >>"$CALLS" ;;
"syncconf "*) echo "syncconf $2" >>"$CALLS" ;;
esac
FAKE
fake wg-quick <<<'exit 0'
fake qrencode <<<'cat >/dev/null; echo QR'
# shellcheck disable=SC2016  # expands in the fake, not here
fake sudo <<<'[[ $1 == -u ]] && shift 2; [[ $1 == -n ]] && shift; exec "$@"'
# shellcheck disable=SC2016
fake ssh <<<'shift 3; WG_DIR=$CLIENT_DIR exec "$@"'
# Keeps the scheduled rollback so a test can fire it.
# shellcheck disable=SC2016
fake systemd-run <<<'while [[ $1 != bash ]]; do shift; done; printf "%q " "$@" >"$ROLLBACK"'

# shellcheck source=../wg_peers.sh
. "$FEATURES_LIB_DIR/wg_peers.sh"

reset_tunnel() {
	printf '[Interface]\nPrivateKey = S\n\n[Peer] # peer:phone\nPublicKey = OTHERPUB\nAllowedIPs = 10.8.0.2/32\n\n[Peer] # peer:lap\nPublicKey = CLIENTPUB\nAllowedIPs = 10.8.0.3/32\n' >"$WG_CONF"
	printf '[Interface]\nPrivateKey = C\n\n[Peer]\nPublicKey = SERVERPUB\nEndpoint = h:51820\n' >"$CLIENT_DIR/kuchynet.conf"
	cp "$WG_CONF" "$TEST_TMPDIR/server.orig"
	cp "$CLIENT_DIR/kuchynet.conf" "$TEST_TMPDIR/client.orig"
	rm -f "$CALLS" "$ROLLBACK"
	echo 0 >"$HANDSHAKE"
}
# The key directly under the peer whose public key is $2.
psk_of() { grep -A1 "^PublicKey = $2\$" "$1" | sed -n 's/^PresharedKey = //p'; }

printf '\n-- a new peer gets a preshared key on both ends --\n'
reset_tunnel
echo SERVERPUB >"$WG_DIR/server_public.key"
(add_phone_peer tablet) >/dev/null
_t_file_has "$WG_CONF" '^PresharedKey = NEWPSK$' "in the server's config"
_t_file_has "$WG_CLIENTS_DIR/tablet.conf" '^PresharedKey = NEWPSK$' "in the config the QR code carries"

printf '\n-- add-psk over SSH, handshake follows --\n'
reset_tunnel
echo $(($(date +%s) + 60)) >"$HANDSHAKE"
(add_peer_psk lap me@lap) >/dev/null
_t_eq NEWPSK "$(psk_of "$WG_CONF" CLIENTPUB)" "server: on the named peer"
_t_eq "" "$(psk_of "$WG_CONF" OTHERPUB)" "server: not on the other peer"
_t_eq NEWPSK "$(psk_of "$CLIENT_DIR/kuchynet.conf" SERVERPUB)" "client: on the server's peer"
_t_called 'set wg0 CLIENTPUB psk=NEWPSK' "server: applied live"
_t_called 'set kuchynet SERVERPUB psk=NEWPSK' "client: applied live"
_t_not "server: no backup left behind" test -e "$WG_CONF.before-psk"
bash "$ROLLBACK"
_t_eq NEWPSK "$(psk_of "$CLIENT_DIR/kuchynet.conf" SERVERPUB)" "client: the later check keeps the key"
_t_not "client: and removes the backup" test -e "$CLIENT_DIR/kuchynet.conf.before-psk"

printf '\n-- a second run replaces the key --\n'
(add_peer_psk lap me@lap) >/dev/null
_t_eq 1 "$(grep -c PresharedKey "$WG_CONF")" "one key on the server"
_t_eq 1 "$(grep -c PresharedKey "$CLIENT_DIR/kuchynet.conf")" "one key on the client"

printf '\n-- add-psk over SSH, no handshake: both ends go back --\n'
reset_tunnel
export PSK_WAIT_S=0
no_handshake() { add_peer_psk lap me@lap; }
_t_exits_nonzero no_handshake "it fails"
_t_ok "server: config is the old one" cmp -s "$WG_CONF" "$TEST_TMPDIR/server.orig"
_t_called 'syncconf wg0' "server: old config applied live"
bash "$ROLLBACK"
_t_ok "client: config is the old one" cmp -s "$CLIENT_DIR/kuchynet.conf" "$TEST_TMPDIR/client.orig"
_t_called 'syncconf kuchynet' "client: old config applied live"
# Without its backup the check once wrote an empty file over the config.
bash "$ROLLBACK"
_t_ok "client: a check without a backup leaves the config alone" \
	cmp -s "$CLIENT_DIR/kuchynet.conf" "$TEST_TMPDIR/client.orig"

printf '\n-- the far end cannot schedule its rollback: nothing changes --\n'
reset_tunnel
fake systemd-run <<<'exit 1'
_t_exits_nonzero no_handshake "it fails"
_t_ok "client: config is the old one" cmp -s "$CLIENT_DIR/kuchynet.conf" "$TEST_TMPDIR/client.orig"
_t_ok "server: config is the old one" cmp -s "$WG_CONF" "$TEST_TMPDIR/server.orig"
_t_not "nothing applied live" test -e "$CALLS"

printf '\n-- without SSH: the stored client config is shown again --\n'
reset_tunnel
cp "$CLIENT_DIR/kuchynet.conf" "$WG_CLIENTS_DIR/lap.conf"
_t_has "$(add_peer_psk lap)" QR "a QR code to scan"
_t_eq NEWPSK "$(psk_of "$WG_CLIENTS_DIR/lap.conf" SERVERPUB)" "with the key in it"
_t_eq NEWPSK "$(psk_of "$WG_CONF" CLIENTPUB)" "and on the server"

_t_report "wg_peers"
