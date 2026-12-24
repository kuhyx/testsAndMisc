#!/bin/bash
# i3blocks battery indicator, zero-fork per invocation.
#
#   🔋 63% 2h41m left      on battery, estimated time until empty
#   ⚡ 91% 0h22m to full   charging, estimated time until full
#   🔌 100% full           plugged in, not charging
#
# Reads /sys/class/power_supply directly instead of forking `acpi | awk`.
# Prints nothing on a machine without a battery, so i3bar hides the block and
# the desktop and the laptop can share one config.

set -euo pipefail

SUPPLY_DIR=${BATTERY_SUPPLY_DIR:-/sys/class/power_supply}

GREEN='#50FA7B'
YELLOW='#F1FA8C'
RED='#FF5555'
CYAN='#8BE9FD'

# BAT* only: wireless mice and headsets also register as batteries, under
# other names (hidpp_battery_0, ...).
bat=''
for d in "$SUPPLY_DIR"/BAT*/; do
	if [[ -r ${d}capacity ]]; then
		bat=$d
		break
	fi
done
[[ -n $bat ]] || exit 0

# read_attr VAR NAME DEFAULT: a sysfs read can fail even on a readable file
# (ENODEV while the battery is being swapped), hence the default.
read_attr() {
	local value=''
	if [[ -r $bat$2 ]]; then
		read -r value 2>/dev/null <"$bat$2" || true
	fi
	printf -v "$1" '%s' "${value:-$3}"
}

# Assigned by name inside read_attr.
cap='' status='' now='' full='' rate=''
read_attr cap capacity 0
read_attr status status Unknown

# Drivers report either energy (µWh, µW) or charge (µAh, µA); the ratio is
# hours in both cases. Some report the discharge rate as a negative number.
if [[ -r ${bat}energy_now ]]; then
	read_attr now energy_now 0
	read_attr full energy_full 0
	read_attr rate power_now 0
else
	read_attr now charge_now 0
	read_attr full charge_full 0
	read_attr rate current_now 0
fi
rate=${rate#-}

# set_duration AMOUNT: hours and minutes to move AMOUNT at the current rate.
# The rate reads 0 for a few seconds after plugging or unplugging.
set_duration() {
	local minutes
	duration='…'
	if ((rate > 0 && $1 > 0)); then
		minutes=$(($1 * 60 / rate))
		printf -v duration '%dh%02dm' "$((minutes / 60))" "$((minutes % 60))"
	fi
}

case $status in
Charging)
	set_duration "$((full - now))"
	icon='⚡'
	color=$CYAN
	detail=" $duration to full"
	;;
Discharging)
	set_duration "$now"
	icon='🔋'
	detail=" $duration left"
	if ((cap < 15)); then
		color=$RED
	elif ((cap < 35)); then
		color=$YELLOW
	else
		color=$GREEN
	fi
	;;
Full)
	icon='🔌'
	color=$GREEN
	detail=' full'
	;;
*)
	# "Not charging": plugged in, held at a charge limit.
	icon='🔌'
	color=$GREEN
	detail=''
	;;
esac

printf '<span color="%s">%s %s%%%s</span>\n' "$color" "$icon" "$cap" "$detail"
