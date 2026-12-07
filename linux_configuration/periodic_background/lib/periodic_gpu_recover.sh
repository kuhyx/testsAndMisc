#!/bin/bash
# Sourced by setup_periodic_system.sh: installs gpu-hang-recover (restart the
# display manager when nouveau kills Xorg's GPU channel), session-resume
# (save the open windows, reopen them after that restart) and x-guard (undo
# a Mesa change that broke X, else open Claude on tty9) and the
# linux-mainline boot-tries hook from system-maintenance. Needs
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
	install -d -m 0755 "$lib"
	install -m 0755 "$BIN_TEMPLATES/session_resume.py" "$lib/session_resume.py"
	install -m 0644 "$BIN_TEMPLATES/_session_resume_core.py" "$lib/_session_resume_core.py"
	ln -sfn "$lib/session_resume.py" /usr/local/bin/session-resume
	install -m 0644 "$SYSTEMD_TEMPLATES/gpu-hang-recover.service" \
		/etc/systemd/system/gpu-hang-recover.service
	install -m 0644 "$SYSTEMD_TEMPLATES/x-guard.service" /etc/systemd/system/x-guard.service
	install -m 0644 "$SYSTEMD_TEMPLATES/session-resume-snapshot.service" \
		/etc/systemd/user/session-resume-snapshot.service
	systemctl daemon-reload
	systemctl enable gpu-hang-recover.service >/dev/null 2>&1
	systemctl --global enable session-resume-snapshot.service >/dev/null 2>&1
	systemctl enable x-guard.service >/dev/null 2>&1
	# First run checks the X that runs now and saves its Mesa as good.
	[[ -f /var/lib/x-guard/good.list ]] || systemctl start x-guard.service
	if systemctl is-active gpu-hang-recover.service >/dev/null 2>&1; then
		systemctl restart gpu-hang-recover.service
	else
		systemctl start gpu-hang-recover.service
	fi
	echo "✓ gpu-hang-recover.service + x-guard.service enabled; session-resume-snapshot enabled for every user"
}
