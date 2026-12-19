#!/bin/sh
# Install claude-old-shell-shim.zsh first on PATH until the next reboot (it removes itself then).
set -eu
dir=$HOME/.local/share/foss-audit/shims
mkdir -p "$dir"
sed "s/@BOOT_ID@/$(cat /proc/sys/kernel/random/boot_id)/" "$(dirname "$0")/claude-old-shell-shim.zsh" >"$dir/.claude.tmp"
chmod +x "$dir/.claude.tmp"
mv -f "$dir/.claude.tmp" "$dir/claude"
echo "installed $dir/claude (until the next reboot)"
