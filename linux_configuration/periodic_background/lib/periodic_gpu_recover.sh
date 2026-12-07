#!/bin/bash
# Sourced by setup_periodic_system.sh: installs gpu-hang-recover (restart the
# display manager when nouveau kills Xorg's GPU channel) and session-resume
# (save the open windows, reopen them after that restart) from
# system-maintenance. Needs TEMPLATES_BASE, BIN_TEMPLATES, SYSTEMD_TEMPLATES.

install_gpu_hang_recover() {
	echo ""
	echo "Installing GPU hang recovery + session resume..."
	echo "================================================"
	local lib=/usr/local/lib/session-resume
	# install unlinks first: the running loop keeps its old inode.
	install -m 0755 "$BIN_TEMPLATES/gpu-hang-recover.sh" /usr/local/bin/gpu-hang-recover.sh
	install -d -m 0755 "$lib"
	install -m 0755 "$BIN_TEMPLATES/session_resume.py" "$lib/session_resume.py"
	install -m 0644 "$BIN_TEMPLATES/_session_resume_core.py" "$lib/_session_resume_core.py"
	ln -sfn "$lib/session_resume.py" /usr/local/bin/session-resume
	install -m 0644 "$SYSTEMD_TEMPLATES/gpu-hang-recover.service" \
		/etc/systemd/system/gpu-hang-recover.service
	install -m 0644 "$SYSTEMD_TEMPLATES/session-resume-snapshot.service" \
		/etc/systemd/user/session-resume-snapshot.service
	systemctl daemon-reload
	systemctl enable gpu-hang-recover.service >/dev/null 2>&1
	systemctl --global enable session-resume-snapshot.service >/dev/null 2>&1
	if systemctl is-active gpu-hang-recover.service >/dev/null 2>&1; then
		systemctl restart gpu-hang-recover.service
	else
		systemctl start gpu-hang-recover.service
	fi
	echo "✓ gpu-hang-recover.service enabled; session-resume-snapshot enabled for every user"
}
