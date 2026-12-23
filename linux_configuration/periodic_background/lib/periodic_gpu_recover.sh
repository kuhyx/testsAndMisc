#!/bin/bash
# Sourced by setup_periodic_system.sh: installs gpu-hang-recover (restart the
# display manager when nouveau kills Xorg's GPU channel), session-resume
# (save the open windows, reopen them after that restart) and x-guard (undo
# a Mesa change that broke X, else open Claude on tty9), the
# linux-mainline boot-tries hook, x-boot-check (a boot is good only once X
# works), planned-reboot (reboot on purpose, session comes back),
# session-resume-boot-restore (an unplanned boot: session comes back) and the
# hardware watchdog drop-in from system-maintenance. Needs
# TEMPLATES_BASE, BIN_TEMPLATES, SYSTEMD_TEMPLATES.

install_gpu_hang_recover() {
	echo ""
	echo "Installing GPU hang recovery + session resume..."
	echo "================================================"
	local lib=/usr/local/lib/session-resume
	# install unlinks first: the running loop keeps its old inode.
	install -m 0755 "$BIN_TEMPLATES/gpu-hang-recover.sh" /usr/local/bin/gpu-hang-recover.sh
	install -m 0755 "$BIN_TEMPLATES/x-guard.sh" /usr/local/bin/x-guard.sh
	# Each new linux-mainline gets 3 boot tries, then linux boots instead.
	install -m 0755 "$BIN_TEMPLATES/boot-tries-reset.sh" /usr/local/bin/boot-tries-reset.sh
	install -D -m 0644 "$TEMPLATES_BASE/pacman-hooks/linux-mainline-boot-tries.hook" \
		/etc/pacman.d/hooks/linux-mainline-boot-tries.hook
	install -m 0755 "$BIN_TEMPLATES/x-boot-check.sh" /usr/local/bin/x-boot-check.sh
	install -m 0755 "$BIN_TEMPLATES/planned-reboot.sh" /usr/local/bin/planned-reboot.sh
	# A hard hang must reset the board, so it uses up its boot try.
	install -D -m 0644 "$SYSTEMD_TEMPLATES/system.conf.d/90-watchdog.conf" \
		/etc/systemd/system.conf.d/90-watchdog.conf
	install -d -m 0755 "$lib"
	install -m 0755 "$BIN_TEMPLATES/session_resume.py" "$lib/session_resume.py"
	install -m 0644 "$BIN_TEMPLATES/_session_resume_core.py" "$lib/_session_resume_core.py"
	install -m 0644 "$BIN_TEMPLATES/_session_resume_unwarned.py" "$lib/_session_resume_unwarned.py"
	install -m 0644 "$BIN_TEMPLATES/_session_resume_plan.py" "$lib/_session_resume_plan.py"
	install -m 0644 "$BIN_TEMPLATES/_session_resume_io.py" "$lib/_session_resume_io.py"
	install -m 0644 "$BIN_TEMPLATES/_session_resume_closed.py" "$lib/_session_resume_closed.py"
	ln -sfn "$lib/session_resume.py" /usr/local/bin/session-resume
	install -m 0644 "$SYSTEMD_TEMPLATES/gpu-hang-recover.service" \
		/etc/systemd/system/gpu-hang-recover.service
	install -m 0644 "$SYSTEMD_TEMPLATES/x-guard.service" /etc/systemd/system/x-guard.service
	install -m 0644 "$SYSTEMD_TEMPLATES/x-boot-check.service" /etc/systemd/system/x-boot-check.service
	install -m 0644 "$SYSTEMD_TEMPLATES/session-resume-after-reboot.service" \
		/etc/systemd/system/session-resume-after-reboot.service
	install -m 0644 "$SYSTEMD_TEMPLATES/session-resume-snapshot.service" \
		/etc/systemd/user/session-resume-snapshot.service
	install -m 0644 "$SYSTEMD_TEMPLATES/session-resume-boot-restore.service" \
		/etc/systemd/user/session-resume-boot-restore.service
	systemctl daemon-reload
	systemctl enable gpu-hang-recover.service >/dev/null 2>&1
	systemctl --global enable session-resume-snapshot.service session-resume-boot-restore.service >/dev/null 2>&1
	systemctl enable x-guard.service >/dev/null 2>&1
	systemctl enable x-boot-check.service session-resume-after-reboot.service >/dev/null 2>&1
	# Feed the watchdog now, not only after the next boot.
	systemctl daemon-reexec
	# First run checks the X that runs now and saves its Mesa as good.
	[[ -f /var/lib/x-guard/good.list ]] || systemctl start x-guard.service
	if systemctl is-active gpu-hang-recover.service >/dev/null 2>&1; then
		systemctl restart gpu-hang-recover.service
	else
		systemctl start gpu-hang-recover.service
	fi
	echo "✓ gpu-hang-recover, x-guard, x-boot-check, session-resume-after-reboot enabled; watchdog on; session-resume-snapshot and -boot-restore enabled for every user"
}
