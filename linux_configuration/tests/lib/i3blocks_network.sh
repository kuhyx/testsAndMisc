#!/bin/bash
# i3blocks efficiency: which interface the network block (ethernet.sh) shows.
# Sourced by test_i3blocks_efficiency.sh; inherits its strict mode and its
# helpers (fail, assert_equals) plus the BIN_DIR / TMP_DIR / I3BLOCKS_DIR paths.

# fake_nic NAME STATE KIND   KIND: wired | wifi | virtual (no device link)
fake_nic() {
	mkdir -p "$NET/$1"
	printf '%s\n' "$2" >"$NET/$1/operstate"
	[[ $3 == virtual ]] || mkdir -p "$NET/$1/device"
	[[ $3 != wifi ]] || mkdir -p "$NET/$1/wireless"
}

run_network_block() {
	PATH="$BIN_DIR:$PATH" I3BLOCKS_NET_DIR="$NET" bash "$I3BLOCKS_DIR/ethernet.sh"
}

i3_tests_network() {
	printf 'Checking the network block picks wired, then Wi-Fi...\n'
	local NET="$TMP_DIR/net"
	# ip: each interface has one address, and its name says which one was asked.
	cat >"$BIN_DIR/ip" <<'STUB'
#!/bin/bash
while [[ $# -gt 0 && $1 != dev ]]; do shift; done
case ${2:-} in
enp*) echo "2: $2 inet 10.0.0.2/24 scope global $2" ;;
wlan*) echo "3: $2 inet 10.0.0.3/24 scope global $2" ;;
br-*) echo "4: $2 inet 172.17.0.1/16 scope global $2" ;;
esac
STUB
	chmod +x "$BIN_DIR/ip"

	# The laptop, 2026-12-24: online over Wi-Fi with no cable read "down".
	fake_nic br-1 up virtual
	fake_nic enp0 down wired
	fake_nic wlan0 up wifi
	assert_equals '📶 10.0.0.3/24' "$(run_network_block)" \
		'network block should show Wi-Fi when no cable is up'

	printf 'up\n' >"$NET/enp0/operstate"
	assert_equals '🌐 10.0.0.2/24' "$(run_network_block)" \
		'network block should prefer the wired link'

	printf 'down\n' >"$NET/enp0/operstate"
	printf 'down\n' >"$NET/wlan0/operstate"
	assert_equals '🌐 down' "$(run_network_block)" \
		'network block should say down when neither link is up'

	rm "$BIN_DIR/ip"
	return 0
}
