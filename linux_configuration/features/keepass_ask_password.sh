#!/bin/bash
# keepass_ask_password.sh: ask for a KeePass password in the terminal and print it on stdout.
#
# Shows one dot per typed character, so a missed or doubled key is visible.
# Without a terminal (tests, pipes) it reads one line from stdin.
#
# Usage: PW=$(keepass_ask_password.sh ["prompt"])
# For a vault on another PC, ask here and send the line there. Over "ssh -t" every
# dot would travel there and back first, and typing lags:
#   keepass_ask_password.sh | ssh desktop 'keepass_add_key_file.sh ...'
set -euo pipefail
PROMPT="${1:-KeePass master password}:"
if [[ -t 0 ]] && command -v systemd-ask-password >/dev/null; then
	exec systemd-ask-password --emoji=no --timeout=0 "$PROMPT"
fi
read -rsp "$PROMPT " pw
echo >&2
printf '%s\n' "$pw"
