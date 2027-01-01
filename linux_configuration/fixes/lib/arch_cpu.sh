#!/bin/bash
# CPU governor and IO scheduler tweaks.
#
# Sourced by optimize_arch_desktop.sh; split out to keep it under the 250-line cap.
# Sourced rather than run, so it inherits the caller's strict mode and
# the helper functions and variables defined above the source line.

# ===================================================================
# 1. CPU Governor → performance
# ===================================================================
tweak_cpu_governor() {
	local gov_files
	# CPU_SYSFS_ROOT and the two write targets below default to the real
	# locations and are overridden only by the test harness, which runs
	# un-jailed in CI.
	gov_files=$(find "${CPU_SYSFS_ROOT:-/sys/devices/system/cpu}" -maxdepth 3 -name scaling_governor 2>/dev/null || true)

	if [[ -z $gov_files ]]; then
		log_warn "No CPU governor sysfs files found — skipping."
		return 0
	fi

	# Check current state
	local all_performance=true
	local f
	for f in $gov_files; do
		if [[ $(cat "$f") != "performance" ]]; then
			all_performance=false
			break
		fi
	done

	if [[ $all_performance == "true" ]]; then
		log_ok "All CPU cores already on 'performance' governor — skipping."
		return 0
	fi

	for f in $gov_files; do
		echo "performance" >"$f"
	done

	# Make it persistent via a sysctl-style drop-in using udev rule
	local udev_rule="${UDEV_RULES_DIR:-/etc/udev/rules.d}/60-cpu-governor-performance.rules"
	if [[ ! -f $udev_rule ]]; then
		cat >"$udev_rule" <<'UDEVEOF'
# Set CPU governor to performance on all cores at boot
SUBSYSTEM=="module", DEVPATH=="*/cpu/*", ATTR{scaling_governor}=="*", ATTR{scaling_governor}="performance"
UDEVEOF
	fi

	# Also install cpupower hook as a more reliable persistence method
	local cpupower_conf="${CPUPOWER_CONF_FILE:-/etc/default/cpupower}"
	if has_cmd cpupower; then
		if [[ ! -f $cpupower_conf ]] || ! grep -q "^governor='performance'" "$cpupower_conf" 2>/dev/null; then
			mkdir -p "$(dirname "$cpupower_conf")"
			cat >"$cpupower_conf" <<'CPUEOF'
# /etc/default/cpupower — managed by optimize_arch_desktop.sh
governor='performance'
CPUEOF
			systemctl enable cpupower.service 2>/dev/null || true
		fi
	fi

	return 0
}

# ===================================================================
# 2. I/O Scheduler per drive type
# ===================================================================
# What iocost (the weights of the kernel itself) counts as the speed of an NVMe
# disk. Low for writes: bursts of writes are what makes the reads of an app wait.
# The goals: 95 of 100 reads in 1 ms and writes in 2 ms. Programs of a low weight
# wait when a goal is missed; when all is calm the disk goes up to 4 times faster
# than the model. Without that "max", iocost held the whole disk at 340 MB/s.
readonly IO_COST_MODEL="ctrl=user model=linear rbps=1500000000 rseqiops=60000 rrandiops=60000 wbps=250000000 wseqiops=15000 wrandiops=12000"
# The kernel also holds back writes of files while a read takes over 0.3 ms. It was
# on in the measurements, and turning iocost on ends it unless it is set by hand.
readonly IO_WRITE_LIMIT_USEC=300
readonly IO_COST_GOALS="enable=1 ctrl=user rpct=95.00 rlat=1000 wpct=95.00 wlat=2000 min=50.00 max=400.00"

tweak_io_scheduler() {
	local changed=false
	local cost="${IO_COST_ROOT:-/sys/fs/cgroup}/io.cost"

	local block_dev
	local block_root="${BLOCK_SYSFS_ROOT:-/sys/block}"
	for block_dev in "$block_root"/sd* "$block_root"/nvme* "$block_root"/vd*; do
		[[ -d $block_dev ]] || continue
		local sched_file="$block_dev/queue/scheduler"
		[[ -f $sched_file ]] || continue

		local dev_name
		dev_name=$(basename "$block_dev")
		local rotational
		rotational=$(cat "$block_dev/queue/rotational" 2>/dev/null || echo 1)
		local current
		current=$(sed 's/.*\[\(.*\)\].*/\1/' "$sched_file" 2>/dev/null || true)

		local target
		if [[ $dev_name == nvme* ]]; then
			# Something has to read the weights of tweak_desktop_priority, or a dozen
			# builds take the disk from the browser (2026-12-23). bfq does, but all
			# programs share its 256 places and builds fill them, so an app waits
			# where no weight counts. iocost has no such places. Mail, started during
			# a build with its files not in RAM: 0.9 s with bfq, 0.55 s (2027-01-01).
			target="bfq"
			[[ ! -f $cost.qos ]] || target="none"
		elif [[ $rotational -eq 0 ]]; then
			target="mq-deadline"
		else
			target="bfq"
		fi

		if [[ $dev_name == nvme* && $target == none ]]; then
			echo none >"$sched_file" 2>/dev/null || true
			echo "$IO_WRITE_LIMIT_USEC" >"$block_dev/queue/wbt_lat_usec" 2>/dev/null || true
			local number
			number=$(cat "$block_dev/dev")
			{ echo "$number $IO_COST_MODEL" >"$cost.model" &&
				echo "$number $IO_COST_GOALS" >"$cost.qos"; } 2>/dev/null ||
				log_warn "$dev_name: iocost did not start."
		fi

		if [[ $current == "$target" ]]; then
			log_ok "$dev_name: already using '$target' scheduler."
			continue
		fi

		echo "$target" >"$sched_file" 2>/dev/null || true
		log_info "$dev_name: scheduler changed from '$current' to '$target'."
		changed=true
	done

	# Persist via udev rule. A hand-made rule stays; the older ones of this script
	# ("none" without weights, and bfq) are replaced.
	local nvme_why="BFQ (this kernel has no iocost): the desktop goes before builds"
	local nvme_set='ATTR{queue/scheduler}="bfq"'
	if [[ -f $cost.qos ]]; then
		nvme_why="iocost and no scheduler: the desktop goes before builds"
		nvme_set="ATTR{queue/scheduler}=\"none\", ATTR{queue/wbt_lat_usec}=\"$IO_WRITE_LIMIT_USEC\", RUN+=\"/bin/sh -c 'echo %M:%m $IO_COST_MODEL > /sys/fs/cgroup/io.cost.model; echo %M:%m $IO_COST_GOALS > /sys/fs/cgroup/io.cost.qos'\""
	fi
	local udev_rule="${UDEV_RULES_DIR:-/etc/udev/rules.d}/60-io-scheduler.rules"
	if [[ ! -f $udev_rule ]] || grep -qE '^# NVMe: (no scheduler|BFQ|iocost)' "$udev_rule"; then
		cat >"$udev_rule" <<IOEOF
# NVMe: $nvme_why
ACTION=="add|change", KERNEL=="nvme[0-9]*", ENV{DEVTYPE}=="disk", $nvme_set
# SATA SSD: mq-deadline (low latency)
ACTION=="add|change", KERNEL=="sd[a-z]", ATTR{queue/rotational}=="0", ATTR{queue/scheduler}="mq-deadline"
# HDD: BFQ (fair bandwidth allocation)
ACTION=="add|change", KERNEL=="sd[a-z]", ATTR{queue/rotational}=="1", ATTR{queue/scheduler}="bfq"
IOEOF
	fi

	if [[ $changed == "false" ]]; then
		log_ok "All I/O schedulers already optimal."
	fi

	return 0
}

# ===================================================================
# Apply all tweaks
# ===================================================================
