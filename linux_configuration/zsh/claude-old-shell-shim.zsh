#!/usr/bin/zsh -f
# claude-old-shell-shim: terminals opened before claude-tty-fix.zsh put `claude` into the board's tmux
# (kuhy, 2026-12-19: "make it work even in terminals already opened") still hold the old `claude` function, which
# runs `command claude --system-prompt-file ...`. This file, first on PATH (installed as
# ~/.local/share/foss-audit/shims/claude by install-claude-old-shell-shim.sh), catches that call, drops the flags
# the old function added and runs the new wrapper in a fresh interactive zsh: tmux, as in a new terminal.
# The new wrapper marks its own calls CC_WRAP_V=2; those, headless runs, subcommands and anything without a tty
# go straight to the real binary. After a reboot every shell is new, so the shim deletes itself.
real=${CC_SHIM_REAL:-$HOME/.local/bin/claude}
boot=@BOOT_ID@
if [[ $(</proc/sys/kernel/random/boot_id) != $boot ]]; then
    rm -f -- $0
    exec $real "$@"
fi
if [[ -z ${CC_WRAP_V:-} && -z ${TMUX:-} && ${CC_TMUX:-1} != 0 && -t 0 && -t 1 && ${1:-} == --system-prompt-file ]]; then
    while (( $# )); do
        case $1 in
            --system-prompt-file|--debug-file) shift 2 ;;
            --strict-mcp-config) shift ;;
            --mcp-config) [[ ${2:-} == $HOME/.claude/mcp-always/servers.json ]] || break; shift 2 ;;
            *) break ;;
        esac
    done
    unset CC_CONTINUE_INPLACE
    exec zsh -ic 'claude "$@"' zsh "$@"
fi
exec $real "$@"
