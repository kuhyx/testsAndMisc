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

# Host an interactive session in the board's tmux, as todoImplementer's cards are (kuhy, 2026-12-19: closing the
# window must not end it). Closing the terminal window only detaches: claude runs on, the board shows it as one of
# his sessions in a board pane (`ti-s-*`, todoimpl/sessions/termsession.py) where Send pastes into it and Open
# shows it again (or: tmux -L todoimpl attach -t '=<name>'). A reboot ends tmux; cc_revive.py brings it back at
# login. The session has no tmux prefix key (Ctrl-B stays Claude's) and no status line, and ends with claude.
# Not for: inside tmux already, headless (-p), subcommands, --help/--version, no tty. Opt out: export CC_TMUX=0.
_claude_in_tmux() {
    [[ -z "${TMUX:-}" && "${CC_TMUX:-1}" != 0 && -t 0 && -t 1 ]] || return 1
    (( $+commands[tmux] )) || return 1
    local a
    for a in "$@"; do
        [[ $a == (-p|--print|-h|--help|-v|--version) ]] && return 1
    done
    (( ${${(s: :)_claude_subcmds}[(Ie)${1:-}]} )) && return 1
    local -a t=(tmux -L "${CC_TMUX_SOCKET:-todoimpl}")  # another socket only for tests
    if ! "${t[@]}" list-sessions >/dev/null 2>&1; then
        # Never start the server from here (it belongs to todoimpl-tmux.service: its config, its cgroup).
        systemctl --user start todoimpl-tmux.service >/dev/null 2>&1
        for a in {1..20}; do "${t[@]}" list-sessions >/dev/null 2>&1 && break; sleep 0.1; done
        "${t[@]}" list-sessions >/dev/null 2>&1 || return 1
    fi
    # The pane gets this shell's exported env (the server's own is the unit's bare one).
    local -a envs
    local k
    for k in ${(k)parameters[(R)*export*]}; do
        [[ $k == (TMUX|TMUX_PANE|PWD|OLDPWD|SHLVL|_|TERM|COLUMNS|LINES|CC_CONTINUE_INPLACE|CC_WRAP_V) ]] && continue
        envs+=(-e "$k=${(P)k}")
    done
    # In his own app.slice scope, not the tmux unit's todoimpl.slice (the board's memory cap and CPU weight 20).
    local name="ti-s-t$(date +%s)-$$" line="zsh -ic ${(q)${(j: :)${(q)@}}}"
    (( $+commands[systemd-run] )) && line="systemd-run --user --scope --quiet --collect --slice=app.slice -- $line"
    "${t[@]}" new-session -d -s "$name" -x "${COLUMNS:-200}" -y "${LINES:-50}" -c "$PWD" \
        "${envs[@]}" -e CC_TMUX_WRAPPED=1 "$line" || return 1
    # From here claude runs in the pane: never return 1 (the caller would start a second one). Option targets
    # are "=name:" (tmux 3.8 resolves a bare "=name" there as a window and says "no such session").
    "${t[@]}" set-option -t "=$name:" prefix None \; set-option -t "=$name:" prefix2 None \; \
        set-option -t "=$name:" status off \; set-option -w -t "=$name:" remain-on-exit off
    "${t[@]}" attach-session -t "=$name:" || print -u2 "claude: running in tmux: tmux -L ${t[3]} attach -t '=$name'"
    return 0
}

claude() {
    # Claude Code's shell snapshot (the `!` prompt, the Bash tool) keeps this
    # function but drops the helper and $_claude_subcmds: run the plain binary there.
    if (( ! ${+functions[_claude_strip_proxy_up]} )); then
        command claude "$@"
        return $?
    fi

    _claude_in_tmux claude "$@" && return 0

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
    local _sub=0
    if (( ${${(s: :)_claude_subcmds}[(Ie)${1:-}]} )); then
        _sub=1
    else
        _claude_cmd+=(--system-prompt-file ~/.claude/min-system-prompt.txt --strict-mcp-config)
        # The few servers every session gets (read-only Gmail, scripts/gmail_mcp.py).
        [[ -f ~/.claude/mcp-always/servers.json ]] && _claude_cmd+=(--mcp-config ~/.claude/mcp-always/servers.json)
    fi

    # CLAUDE_TTY_FIX_OFF=1 skips only the terminal handling (nomonitor, debug
    # file, reset); the in-place loop below runs either way.
    local _fix=1
    [[ -n "${CLAUDE_TTY_FIX_OFF:-}" ]] && _fix=0

    # `localoptions` confines the option change to this function; `nomonitor`
    # disables job control so claude shares the shell's (foreground) process group.
    (( _fix )) && setopt localoptions nomonitor

    # Continue IN PLACE at the context cap (cc-token-lens cc_continue_launch.py,
    # route inplace): each session gets a one-shot request file in
    # $CC_CONTINUE_INPLACE. At the cap the launcher writes the next session there
    # (its cwd, then one arg per line) and ends this one with SIGTERM; the loop
    # below then starts it in this same terminal, as if you had typed /clear and
    # "Implement <handoff>". No request file (a normal exit): the loop ends.
    local _dbg _req _rc _cwd
    local -a _next
    while :; do
        (( _sub )) || _claude_strip_proxy_up || return 1

        # Always-on debug capture (turn off: `export CLAUDE_DEBUG_LOG_OFF=1`). The
        # trace goes to a FILE, not the screen, so the next real startup-race failure
        # is recorded faithfully — same wrapper, same env, same nomonitor, no
        # `script` surrogate to mask the job-control layer. Keeps the last ~20 logs.
        _dbg=""
        if (( _fix )) && [[ -z "${CLAUDE_DEBUG_LOG_OFF:-}" ]]; then
            mkdir -p ~/.claude/logs 2>/dev/null
            _dbg=~/.claude/logs/claude-$(date +%Y%m%d-%H%M%S)-$$.log
            for f in ~/.claude/logs/claude-*.log(NOm[21,-1]); do rm -f -- "$f"; done
        fi

        _req=~/.claude/cache/cc-continue/inplace/$$-$RANDOM$RANDOM
        mkdir -p ${_req:h} 2>/dev/null
        if [[ -n "$_dbg" ]]; then
            CC_WRAP_V=2 CC_CONTINUE_INPLACE=$_req "${_claude_cmd[@]}" --debug-file "$_dbg" "$@"
        else
            CC_WRAP_V=2 CC_CONTINUE_INPLACE=$_req "${_claude_cmd[@]}" "$@"
        fi
        _rc=$?

        # Only heal a real terminal, and write the reset to /dev/tty (the controlling
        # terminal) rather than stdout — otherwise headless/piped runs like
        # `claude -p '...' | jq` would get escape codes injected into their output.
        if (( _fix )) && [[ -t 1 || -t 2 ]]; then
            printf '%s' "$_claude_tty_reset" > /dev/tty 2>/dev/null
            stty sane < /dev/tty 2>/dev/null
        fi

        # The rename is atomic and fails once the launcher gave this route up
        # (then it opened the session elsewhere): a session never starts twice.
        (( ! _sub )) && command mv -f -- $_req $_req.taken 2>/dev/null || return $_rc
        _next=("${(@f)$(<$_req.taken)}")
        command rm -f -- $_req.taken
        _cwd=$_next[1]
        set -- "${(@)_next[2,-1]}"
        cd -- $_cwd 2>/dev/null
        clear
        print -r -- "claude: context cap, continuing in place in $_cwd: ${@[-1]}"
    done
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
