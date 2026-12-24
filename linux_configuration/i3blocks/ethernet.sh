#!/bin/bash
# i3blocks network indicator with one external helper at most: the wired link
# (🌐), or the Wi-Fi one (📶) when no cable is up. A laptop on Wi-Fi used to
# read "down" while it was online.

set -euo pipefail

SCRIPT_DIR=${BASH_SOURCE[0]%/*}
readonly NET_DIR=${I3BLOCKS_NET_DIR:-/sys/class/net} # a scratch folder in tests
[[ $SCRIPT_DIR == "${BASH_SOURCE[0]}" ]] && SCRIPT_DIR='.'
# shellcheck source=persist_common.sh
source "$SCRIPT_DIR/persist_common.sh"

# Picks a real physical network interface: a wired one that is up, else a Wi-Fi
# one that is up, else any wired one. Virtual interfaces (docker/podman
# bridges, veth pairs, wireguard, tailscale, bonds) must be skipped: they sort
# alphabetically BEFORE enp*/eth*, so taking the first match reported "down"
# forever on a machine with docker installed, even with a live wired link.
# Physical NICs are the ones with a real device symlink under /sys/class/net.
find_network_interface() {
	local iface_path iface state wifi='' fallback=''
	for iface_path in "$NET_DIR"/*; do
		iface=${iface_path##*/}
		[[ $iface == lo ]] && continue
		[[ -e ${iface_path}/device ]] || continue
		[[ -r ${iface_path}/operstate ]] || continue
		read -r state <"${iface_path}/operstate"
		if [[ -d ${iface_path}/wireless ]]; then
			[[ $state == up && -z $wifi ]] && wifi=$iface
			continue
		fi
		# Prefer an interface that is actually up; remember the first physical
		# one so an all-down machine still reports a real NIC rather than none.
		if [[ $state == up ]]; then
			printf '%s\n' "$iface"
			return 0
		fi
		[[ -z $fallback ]] && fallback=$iface
	done
	[[ -n $wifi$fallback ]] || return 1
	printf '%s\n' "${wifi:-$fallback}"
	return 0
}

emit() {
	local iface state addr_output output_line icon='🌐'
	iface=$(find_network_interface) || {
		output_line='🌐 down'
		if i3blocks_update_if_changed_key "ethernet_output" "$output_line"; then
			printf '%s\n' "$output_line"
		fi
		return 0
	}

	read -r state <"${NET_DIR}/${iface}/operstate"
	if [[ $state != up ]]; then
		output_line='🌐 down'
		if i3blocks_update_if_changed_key "ethernet_output" "$output_line"; then
			printf '%s\n' "$output_line"
		fi
		return 0
	fi

	[[ -d ${NET_DIR}/${iface}/wireless ]] && icon='📶'
	addr_output=$(ip -o -4 addr show dev "$iface" scope global 2>/dev/null) || addr_output=''
	if [[ $addr_output =~ ([0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/[0-9]+) ]]; then
		output_line="$icon ${BASH_REMATCH[1]}"
	else
		output_line='🌐 down'
	fi

	if i3blocks_update_if_changed_key "ethernet_output" "$output_line"; then
		printf '%s\n' "$output_line"
	fi
}

is_persist_mode() {
	[[ ${BLOCK_INTERVAL:-} == "persist" ]]
}

emit_throttled() {
	if ! i3blocks_should_emit_by_interval_key "ethernet_emit" "$EMIT_MIN_INTERVAL_S"; then
		return 0
	fi
	emit
}

EMIT_MIN_INTERVAL_S=2

emit

if is_persist_mode; then
	ip monitor link address route 2>/dev/null |
		while read -r line; do
			[[ $line == *"eth"* || $line == *"en"* || $line == *"wl"* || $line == *"inet "* ]] || continue
			emit_throttled
		done
fi
