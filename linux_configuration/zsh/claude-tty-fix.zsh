# ============================================================================
# claude-tty-fix.zsh — make Claude Code survive early typing in a fresh terminal
# ----------------------------------------------------------------------------
# Symptom this fixes:
#   Launch `claude` in a fresh terminal and type/interact during its ~5s startup
#   (instead of waiting) and the process stops with
#       [1] + <pid> suspended (tty input)
#   while the terminal spams sequences like `35;44;41M` (SGR mouse-motion
#   reports) and `997;1n` (the reply to Claude's dark-mode color-scheme probe).
#
# Why it happens (upstream, not our config):
#   Claude Code enables mouse tracking (\e[?1003h) and fires terminal-capability
#   probes the instant it starts. `suspended (tty input)` is a SIGTTIN job-control
#   stop: if the process is stopped mid-init, those terminal modes are never torn
#   down, so the shell — back in the foreground — echoes mouse movement and probe
#   replies as garbage. Known Claude Code bug, closed "not planned":
#   anthropics/claude-code #7807, #11898, #23581, #50032. No CLI flag / env var /
#   setting disables the mouse tracking or the probes, so we wrap the command.
#
# The wrapper does two things:
#   1. PREVENT the stop — run claude with zsh job-control monitoring off, so zsh
#      does not put it in its own background process group and it can never take
#      SIGTTIN. This is the only lever available outside the binary; whether it
#      fully prevents the stop is validated empirically (see the plan). Trade-off:
#      you cannot Ctrl-Z-suspend a claude session while this is active.
#   2. SELF-HEAL — on exit (however claude ended), disable the terminal modes it
#      may have left on and reset the line discipline, so a garble never persists.
#
# Opt-out: `export CLAUDE_TTY_FIX_OFF=1` (skips only the terminal handling).
#
# This function is the ONE way to run Claude Code interactively. Every run gets
# the same lean config (see claude() below); every API request of every Claude
# Code process goes through cc_strip_proxy, set in ~/.claude/settings.json env.
# ============================================================================

# ----------------------------------------------------------------------------
# Safety net for the SIGTTIN-suspend case: when claude is *stopped* (not exited),
# the reset at the end of claude() below can NEVER run — the function is blocked
# inside `command claude`. So a suspended/killed claude leaves mouse tracking on
# and the terminal spews SGR mouse reports (e.g. `35;48;12M`). This precmd hook
# disables mouse tracking before every prompt, so the garble clears on your next
# Enter regardless of how claude died. Emits ONLY invisible mouse/cursor escapes
# (NOT bracketed-paste 2004, which zsh needs) so it can't disturb normal paste.
_claude_mouse_heal() {
    [[ -t 2 ]] || return
    printf '\e[?1000l\e[?1002l\e[?1003l\e[?1006l\e[?25h' > /dev/tty 2>/dev/null
}
autoload -Uz add-zsh-hook 2>/dev/null && add-zsh-hook precmd _claude_mouse_heal

# cc_strip_proxy (systemd user service cc-strip-proxy, Restart=always + watchdog)
# must answer before claude starts, because settings.json sends ALL Claude Code
# API traffic to it. If it doesn't, (re)start the service and wait up to ~3 s.
_claude_strip_proxy_up() {
    local url="https://127.0.0.1:47823/__cc_strip_health" i
    local -a c=(curl -sf --max-time 0.5 --cacert ~/.claude/cc_strip_proxy/trust.pem "$url")
    "${c[@]}" >/dev/null 2>&1 && return 0
    print -ru2 -- "claude: cc_strip_proxy not answering, restarting the cc-strip-proxy service"
    systemctl --user restart cc-strip-proxy.service 2>/dev/null
    for i in {1..30}; do
        "${c[@]}" >/dev/null 2>&1 && return 0
        sleep 0.1
    done
    # Show why, inline: the unit's last error lines this boot. Failure path only, capped at
    # 0.2 s (journalctl itself takes ~0.01-0.1 s); the success path above never gets here.
    local out st
    out=$(timeout 0.2 journalctl --user -u cc-strip-proxy.service -b -p err -n 5 \
        --no-pager --no-hostname -q 2>/dev/null)
    st=$?
    local -a errs=(${(f)out})
    print -ru2 -- "claude: cc_strip_proxy is down."
    if (( $#errs )); then
        print -ru2 -- "claude: last errors of cc-strip-proxy.service (journalctl --user -u cc-strip-proxy -p err):"
        print -rlu2 -- "  "${^errs}
    elif (( st == 124 )); then
        print -ru2 -- "claude: journalctl did not answer within 0.2 s."
    else
        print -ru2 -- "claude: no error lines from cc-strip-proxy.service in the journal this boot."
    fi
    print -ru2 -- "claude: check: python3 ~/.claude/scripts/cc_strip_ctl.py doctor; full log: journalctl --user -u cc-strip-proxy -e"
    return 1
}

# Subcommands of claude 2.1.332 (`claude --help`); the lean flags are not added to these.
typeset -g _claude_subcmds="agents attach auth auto-mode doctor gateway import install kill logs mcp plugin plugins purge respawn rm setup-token stop ultrareview update upgrade"

claude() {
    # Claude Code's shell snapshot (the `!` prompt, the Bash tool) keeps this
    # function but drops the helper and $_claude_subcmds: run the plain binary there.
    if (( ! ${+functions[_claude_strip_proxy_up]} )); then
        command claude "$@"
        return $?
    fi

    # Escape sequences that undo the terminal state Claude may leave enabled if it
    # is stopped/killed before its own teardown runs:
    #   1000/1002/1003/1006 mouse tracking, 1004 focus reporting,
    #   2004 bracketed paste, 25 cursor visibility.
    local -r _claude_tty_reset=$'\e[?1000l\e[?1002l\e[?1003l\e[?1006l\e[?1004l\e[?2004l\e[?25h'

    local -a _claude_cmd=(command claude)

    # Lean config, always: replace the default system prompt with
    # ~/.claude/min-system-prompt.txt and skip MCP servers from ~/.claude.json
    # (only --mcp-config ones load, so the claude-rag/... wrappers below still
    # work but never add the global `peer`). Not for subcommands (`claude mcp ...`).
    if (( ! ${${(s: :)_claude_subcmds}[(Ie)${1:-}]} )); then
        _claude_cmd+=(--system-prompt-file ~/.claude/min-system-prompt.txt --strict-mcp-config)
        _claude_strip_proxy_up || return 1
    fi

    if [[ -n "${CLAUDE_TTY_FIX_OFF:-}" ]]; then
        "${_claude_cmd[@]}" "$@"
        return $?
    fi

    # `localoptions` confines the option change to this function; `nomonitor`
    # disables job control so claude shares the shell's (foreground) process group.
    setopt localoptions nomonitor

    # Always-on debug capture (turn off: `export CLAUDE_DEBUG_LOG_OFF=1`). The
    # trace goes to a FILE, not the screen, so the next real startup-race failure
    # is recorded faithfully — same wrapper, same env, same nomonitor, no
    # `script` surrogate to mask the job-control layer. Keeps the last ~20 logs.
    local _dbg=""
    if [[ -z "${CLAUDE_DEBUG_LOG_OFF:-}" ]]; then
        mkdir -p ~/.claude/logs 2>/dev/null
        _dbg=~/.claude/logs/claude-$(date +%Y%m%d-%H%M%S)-$$.log
        for f in ~/.claude/logs/claude-*.log(NOm[21,-1]); do rm -f -- "$f"; done
    fi

    if [[ -n "$_dbg" ]]; then
        "${_claude_cmd[@]}" --debug-file "$_dbg" "$@"
    else
        "${_claude_cmd[@]}" "$@"
    fi
    local -r rc=$?

    # Only heal a real terminal, and write the reset to /dev/tty (the controlling
    # terminal) rather than stdout — otherwise headless/piped runs like
    # `claude -p '...' | jq` would get escape codes injected into their output.
    if [[ -t 1 || -t 2 ]]; then
        printf '%s' "$_claude_tty_reset" > /dev/tty 2>/dev/null
        stty sane < /dev/tty 2>/dev/null
    fi
    return $rc
}

# ============================================================================
# On-demand MCP servers — the niche fleet is NOT loaded every session.
# ----------------------------------------------------------------------------
# Only ~9 broadly-useful servers live in ~/.claude.json and start every time.
# The niche ones live in ~/.claude/mcp-optional/*.json and load only when you
# ask for them via `claude --mcp-config <file>` (the flag MERGES them into the
# global set for that one session). These wrappers call the `claude` FUNCTION
# above, so an on-demand session still gets the TTY fix + self-heal.
#   claude-rag     knowledge-rag + memstack-skills (data dirs pinned, no cwd litter)
#   claude-travel  wander-agent + airbnb
#   claude-sports  sports-hub + sportscore + rundida
#   claude-media   video-analyzer + nakkas + open-museum + go-docs
#   claude-extras  ALL of the above at once
# ============================================================================
claude-rag()    { claude --mcp-config ~/.claude/mcp-optional/rag.json "$@"; }
claude-travel() { claude --mcp-config ~/.claude/mcp-optional/travel.json "$@"; }
claude-sports() { claude --mcp-config ~/.claude/mcp-optional/sports.json "$@"; }
claude-media()  { claude --mcp-config ~/.claude/mcp-optional/media.json "$@"; }
claude-extras() { claude --mcp-config ~/.claude/mcp-optional/*.json "$@"; }
