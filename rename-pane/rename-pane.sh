#!/usr/bin/env bash
# Renames the tmux/psmux pane this Claude Code session runs in (sub-panes only: the main
# "Chef" session is refused). With --sync it also renames the Claude Code session itself,
# by typing "/rename <name>" into this pane a few seconds later (after the turn ends).
# Linux / macOS (tmux) and Windows Git Bash (psmux). Used by the "rename-pane" skill.
#
# Usage:
#   bash rename-pane.sh --name "<new name>" [--sync] [--delay SECONDS]
#   bash rename-pane.sh --check            # only report: SUB, CHEF or NOT_IN_TMUX
#
# Exit codes: 0 OK | 1 error | 2 tmux/psmux missing | 3 not inside tmux/psmux | 5 main (Chef) pane refused
#
# Main-pane detection (any match = Chef). Override the names with env vars if you changed them
# in Start-ClaudeAgents (CLAUDE_CHEF_TITLE, CLAUDE_CHEF_WINDOW):
#   1. pane option @claude-role = chef (if set),
#   2. pane title starts with "Chef's Main session",
#   3. window is "Chef" (or "Chef-<n>", from a second session such as agents-2) and this is
#      the oldest pane of that window.

set -uo pipefail

NAME=""; SYNC=0; DELAY=3; CHECK=0
DEFAULT_CHEF_TITLE="Chef's Main session"
CHEF_TITLE="${CLAUDE_CHEF_TITLE:-$DEFAULT_CHEF_TITLE}"
CHEF_WINDOW="${CLAUDE_CHEF_WINDOW:-Chef}"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --name)  NAME="${2-}"; shift 2 ;;
        --sync)  SYNC=1; shift ;;
        --delay) DELAY="${2:-3}"; shift 2 ;;
        --check) CHECK=1; shift ;;
        -h|--help) sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "ERROR: unknown option: $1"; exit 1 ;;
    esac
done

# 1. Inside tmux/psmux? Both set TMUX and TMUX_PANE in every pane. If not: do nothing.
if [[ -z "${TMUX:-}" || -z "${TMUX_PANE:-}" ]]; then
    echo "NOT_IN_TMUX: this Claude session is not running inside tmux/psmux. Nothing renamed."
    exit 3
fi

# 2. Binary: psmux (Windows; also ships tmux/pmux aliases) or tmux.
MUX="$(command -v psmux || command -v tmux || command -v pmux || true)"
if [[ -z "$MUX" ]]; then
    echo "MISSING_MULTIPLEXER: tmux/psmux not found on PATH. Nothing renamed."
    exit 2
fi
mux() { "$MUX" "$@"; }
# Chef window of any main session: Chef, Chef-2, Chef-3...
is_chef_window() { [[ "$1" == "$CHEF_WINDOW" || ( "$1" == "$CHEF_WINDOW"-* && "${1#"$CHEF_WINDOW"-}" =~ ^[0-9]+$ ) ]]; }

# 3. Is this the main (Chef) pane?
INFO="$(mux display-message -p -t "$TMUX_PANE" '#{session_name}|#{window_name}|#{window_panes}|#{pane_id}|#{pane_title}' 2>/dev/null)"
if [[ -z "$INFO" ]]; then
    echo "ERROR: could not read pane $TMUX_PANE from $MUX."
    exit 1
fi
IFS='|' read -r SESSION WINDOW NPANES PANE_ID TITLE <<< "$INFO"

ROLE="$(mux show-options -pqv -t "$TMUX_PANE" @claude-role 2>/dev/null || true)"
# Oldest pane of this window (pane IDs only grow): in the Chef window, that is the main session.
FIRST="$(mux list-panes -t "$TMUX_PANE" -F '#{pane_id}' 2>/dev/null | tr -d '%' | sort -n | head -n 1)"

IS_CHEF=0; WHY=""
if   [[ "$ROLE" == "chef" ]];                                   then IS_CHEF=1; WHY="pane option @claude-role=chef"
elif [[ "$TITLE" == "$CHEF_TITLE"* ]];                          then IS_CHEF=1; WHY="pane title '$TITLE'"
elif is_chef_window "$WINDOW" && [[ "${PANE_ID#%}" == "$FIRST" ]]; then IS_CHEF=1; WHY="first pane of window '$WINDOW'"
fi

if [[ "$CHECK" -eq 1 ]]; then
    if [[ "$IS_CHEF" -eq 1 ]]; then echo "CHEF: $PANE_ID in session '$SESSION', window '$WINDOW' ($WHY)"; exit 5; fi
    echo "SUB: $PANE_ID in session '$SESSION', window '$WINDOW', title '$TITLE'"; exit 0
fi

if [[ "$IS_CHEF" -eq 1 ]]; then
    echo "CHEF_REFUSED: this is the main session ($WHY). Renaming it is not allowed. Nothing renamed."
    exit 5
fi

# 4. Validate the name.
NAME="$(printf '%s' "$NAME" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
if [[ -z "$NAME" ]]; then echo "ERROR: no name given (--name)."; exit 1; fi
if [[ ${#NAME} -gt 50 ]]; then echo "ERROR: name is longer than 50 characters."; exit 1; fi
if [[ ! "$NAME" =~ ^[A-Za-z0-9\ ._:/()+@-]+$ ]]; then
    echo "ERROR: name '$NAME' may only contain letters, digits, spaces and . _ - : / ( ) + @"
    exit 1
fi
# Names beginning with "Chef" (any casing) belong to the main session: see rename-chef-pane.
if [[ "${NAME:0:4}" =~ ^[Cc][Hh][Ee][Ff]$ || "$NAME" == "$CHEF_TITLE"* ]] || is_chef_window "$NAME"; then
    echo "ERROR: '$NAME' begins with 'Chef', reserved for the main session (rename it with rename-chef-pane)."
    exit 1
fi

# 5. Rename the pane. Stop programs (Claude Code) from overwriting the title, then set it.
mux set-option -p -t "$TMUX_PANE" allow-set-title off >/dev/null 2>&1 || true   # tmux >= 3.5 / psmux
mux set-option -p -t "$TMUX_PANE" @title "$NAME"     >/dev/null 2>&1 || true   # used by new-pane's border format
if ! mux select-pane -t "$TMUX_PANE" -T "$NAME" >/dev/null 2>&1; then
    echo "ERROR: $MUX select-pane -T failed."
    exit 1
fi

# Show pane titles in the borders if they are off (running server only).
BS="$(mux show-options -gv pane-border-status 2>/dev/null || true)"
if [[ -z "$BS" || "$BS" == "off" ]]; then
    mux set-option -g pane-border-status top >/dev/null 2>&1 || true
    mux set-option -g pane-border-format ' #{pane_index}: #{?@title,#{@title},#{pane_title}} ' >/dev/null 2>&1 || true
fi

# A pane alone in its own window (new-pane "window" layout): rename the window too.
WIN_MSG=""
if [[ "$NPANES" == "1" ]] && ! is_chef_window "$WINDOW"; then
    if mux rename-window -t "$TMUX_PANE" "$NAME" >/dev/null 2>&1; then
        mux set-option -w -t "$TMUX_PANE" automatic-rename off >/dev/null 2>&1 || true
        WIN_MSG=" (window renamed too)"
    fi
fi

NOW="$(mux display-message -p -t "$TMUX_PANE" '#{pane_title}' 2>/dev/null || true)"
if [[ "$NOW" != "$NAME" ]]; then
    echo "ERROR: pane title is '$NOW' after renaming, expected '$NAME'."
    exit 1
fi

# 6. --sync: rename the Claude Code session too, by typing "/rename <name>" into this pane
#    once the current turn has ended. Runs detached so this script returns at once.
SYNC_MSG=""
if [[ "$SYNC" -eq 1 ]]; then
    [[ "$DELAY" =~ ^[0-9]+$ ]] || DELAY=3
    JOB="$(mktemp "${TMPDIR:-/tmp}/rename-pane-sync-XXXXXX")"
    {
        echo '#!/usr/bin/env sh'
        printf 'sleep %s\n' "$DELAY"
        printf '%q send-keys -t %q %q\n' "$MUX" "$TMUX_PANE" "/rename $NAME"
        echo 'sleep 1'
        printf '%q send-keys -t %q Enter\n' "$MUX" "$TMUX_PANE"
        printf 'rm -f %q\n' "$JOB"
    } > "$JOB"
    # %q output is bash syntax: run the job with bash.
    nohup bash "$JOB" >/dev/null 2>&1 &
    SYNC_MSG="; Claude session will be renamed with '/rename $NAME' in ${DELAY}s"
fi

echo "OK: pane $PANE_ID renamed to '$NAME'$WIN_MSG$SYNC_MSG"
exit 0
