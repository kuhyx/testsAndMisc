#!/bin/bash
# teatr_backup_copy.sh: keep a second copy of the teatr-pw backups on this laptop.
#
# The desktop makes them every Monday, on the same disk as everything else it
# has. They are encrypted before they get here, and the key is not on this
# laptop. teatr-pw's rule (DOCS-backups.md): no copy is older than 30 days,
# so erased personal data does not live on in old backups. That is why this
# runs daily: deleting depends on the date, and the same run fetches new ones.
#
# Usage: teatr_backup_copy.sh          fetch new backups, delete old ones
#        teatr_backup_copy.sh install  do that daily (systemd user timer)
set -euo pipefail

readonly SOURCE="${TEATR_COPY_FROM:-desktop:data/teatr-pw-backups/}"
readonly DIR="${TEATR_COPY_DIR:-$HOME/data/teatr-pw-backups}"
readonly MAX_AGE_DAYS=30
readonly STALE_DAYS=8 # one weekly backup and a day: older means the copying or the backup broke
readonly STAMP_RE='^([0-9]{4})([0-9]{2})([0-9]{2})T[0-9]{6}Z$'
NOW="${TEATR_COPY_NOW:-$(date +%s)}"
readonly NOW

# age_days STAMP: how many whole days ago that backup was made.
age_days() {
	[[ $1 =~ $STAMP_RE ]] || return 1
	local made
	made=$(date -u -d "${BASH_REMATCH[1]}-${BASH_REMATCH[2]}-${BASH_REMATCH[3]} ${1:9:2}:${1:11:2}:${1:13:2}" +%s) || return 1
	echo $(((NOW - made) / 86400))
}

copy() {
	local path name age newest="" failed=0
	(umask 077 && mkdir -p "$DIR")
	# No --delete: a broken or empty disk on the desktop must not empty this copy too.
	rsync -rt --chmod=D700,F600 --exclude='*.partial' -e 'ssh -o BatchMode=yes -o ConnectTimeout=20' \
		"$SOURCE" "$DIR/" || failed=1
	for path in "$DIR"/*/; do
		name=$(basename "$path")
		age=$(age_days "$name") || continue
		if ((age >= MAX_AGE_DAYS)); then
			rm -rf "${DIR:?}/$name"
			echo "deleted $name ($age days old)"
		elif [[ -z $newest ]] || ((age < newest)); then
			newest=$age
		fi
	done
	((failed == 0)) || echo "could not reach the desktop; the next run tries again" >&2
	if [[ -z $newest ]] || ((newest > STALE_DAYS)); then
		echo "FAIL newest backup here: ${newest:-none}${newest:+ days old}" >&2
		DISPLAY="${DISPLAY:-:0}" timeout 5 notify-send -u critical "teatr-pw backups are not reaching this laptop" \
			"Newest copy: ${newest:-none}${newest:+ days old}. See: journalctl --user -u teatr-backup-copy" || true
		return 1
	fi
	echo "ok newest backup here is $newest days old"
}

install_timer() {
	local units="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
	mkdir -p "$units"
	cat >"$units/teatr-backup-copy.service" <<UNIT
[Unit]
Description=Copy the encrypted teatr-pw backups from the desktop, delete those over $MAX_AGE_DAYS days old

[Service]
Type=oneshot
ExecStart=$(readlink -f "$0")
UNIT
	# 05:30: the desktop backs up on Mondays at 04:30 and deletes old ones at 05:00.
	cat >"$units/teatr-backup-copy.timer" <<UNIT
[Unit]
Description=Daily copy of the teatr-pw backups

[Timer]
OnCalendar=*-*-* 05:30
Persistent=true

[Install]
WantedBy=timers.target
UNIT
	systemctl --user daemon-reload
	systemctl --user enable --now teatr-backup-copy.timer
	systemctl --user start teatr-backup-copy.service
}

case "${1:-}" in
"") copy ;;
install) install_timer ;;
*)
	echo "usage: $(basename "$0") [install]" >&2
	exit 2
	;;
esac
