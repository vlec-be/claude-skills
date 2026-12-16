#!/usr/bin/env bash
# Renames the main "Chef" tmux/psmux pane this Claude Code session runs in. With --sync-window
# it also renames the window, if config.json allows it (allow_window_sync).
# Linux / macOS (tmux) and Windows Git Bash (psmux). Used by the "rename-chef-pane" skill.
#
# Refused unless this session runs inside tmux/psmux and the pane title already contains "Chef".
# The new name always begins with "Chef": "Energy" becomes "Chef Energy", "chef energy" "Chef energy".
#
# Usage:
#   bash rename-chef-pane.sh --name "Chef Energy" [--sync-window] [--force]
#
# A name already used by another pane or window (any session, case ignored) is refused with
# exit code 7, unless --force.
#
# Exit codes: 0 OK | 1 error / invalid name | 2 tmux/psmux missing | 3 not inside tmux/psmux
#             | 6 not a Chef pane (title without "Chef") | 7 name already in use

set -uo pipefail

NAME=""; SYNC_WINDOW=0; FORCE=0
CONFIG="$(cd -- "$(dirname -- "$0")" && pwd)/config.json"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --name)        NAME="${2-}"; shift 2 ;;
        --sync-window) SYNC_WINDOW=1; shift ;;
        --force)       FORCE=1; shift ;;
        -h|--help)     sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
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

# 3. The current name must already contain "Chef".
INFO="$(mux display-message -p -t "$TMUX_PANE" '#{session_name}|#{window_id}|#{pane_id}|#{window_name}|#{pane_title}' 2>/dev/null)"
if [[ -z "$INFO" ]]; then
    echo "ERROR: could not read pane $TMUX_PANE from $MUX."
    exit 1
fi
IFS='|' read -r SESSION WINDOW_ID PANE_ID WINDOW TITLE <<< "$INFO"
if [[ "$TITLE" != *Chef* ]]; then
    echo "NOT_CHEF: pane title '$TITLE' does not contain 'Chef'. Nothing renamed."
    exit 6
fi

# 4. New name: always begins with "Chef" (added when missing), 50 characters max, safe characters.
NAME="$(printf '%s' "$NAME" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
if [[ -z "$NAME" ]]; then echo "ERROR: no name given (--name)."; exit 1; fi
if [[ "${NAME:0:4}" =~ ^[Cc][Hh][Ee][Ff]$ ]]; then NAME="Chef${NAME:4}"; else NAME="Chef $NAME"; fi
if [[ ${#NAME} -gt 50 ]]; then echo "ERROR: name is longer than 50 characters."; exit 1; fi
if [[ ! "$NAME" =~ ^[A-Za-z0-9\ ._:/()+@\'-]+$ ]]; then
    echo "ERROR: name '$NAME' may only contain letters, digits, spaces and . _ - : / ( ) + @ '"
    exit 1
fi

# 5. Name already used by another pane or window, in any session? (psmux pane/window ids are
#    per session: compare them with the session name.) Refused unless --force.
if [[ "$FORCE" -eq 0 ]]; then
    lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
    WANT="$(lower "$NAME")"; USED=""
    while IFS='|' read -r s id t; do
        [[ "$(lower "$t")" == "$WANT" && ! ( "$s" == "$SESSION" && "$id" == "$PANE_ID" ) ]] && USED+="${USED:+, }pane $id in session '$s'"
    done < <(mux list-panes -a -F '#{session_name}|#{pane_id}|#{pane_title}' 2>/dev/null)
    while IFS='|' read -r s id w; do
        [[ "$(lower "$w")" == "$WANT" && ! ( "$s" == "$SESSION" && "$id" == "$WINDOW_ID" ) ]] && USED+="${USED:+, }window '$w' in session '$s'"
    done < <(mux list-windows -a -F '#{session_name}|#{window_id}|#{window_name}' 2>/dev/null)
    if [[ -n "$USED" ]]; then
        echo "NAME_IN_USE: '$NAME' is already used by $USED. Nothing renamed."
        exit 7
    fi
fi

# 6. Rename the pane. Keep the Chef role, so the sub-pane skills still refuse this pane.
mux set-option -p -t "$TMUX_PANE" @claude-role chef    >/dev/null 2>&1 || true
mux set-option -p -t "$TMUX_PANE" allow-set-title off  >/dev/null 2>&1 || true   # tmux >= 3.5 / psmux
mux set-option -p -t "$TMUX_PANE" @title "$NAME"       >/dev/null 2>&1 || true   # border format of the start script
if ! mux select-pane -t "$TMUX_PANE" -T "$NAME" >/dev/null 2>&1; then
    echo "ERROR: $MUX select-pane -T failed."
    exit 1
fi
NOW="$(mux display-message -p -t "$TMUX_PANE" '#{pane_title}' 2>/dev/null || true)"
if [[ "$NOW" != "$NAME" ]]; then
    echo "ERROR: pane title is '$NOW' after renaming, expected '$NAME'."
    exit 1
fi

# 7. --sync-window: rename the window too, if config.json allows it.
WIN_MSG=""
if [[ "$SYNC_WINDOW" -eq 1 ]]; then
    if ! grep -Eq '"allow_window_sync"[[:space:]]*:[[:space:]]*true' "$CONFIG" 2>/dev/null; then
        WIN_MSG="; window not renamed: allow_window_sync is off in $CONFIG"
    else
        if ! mux rename-window -t "$TMUX_PANE" "$NAME" >/dev/null 2>&1; then
            echo "ERROR: pane renamed, but $MUX rename-window failed."
            exit 1
        fi
        mux set-option -w -t "$TMUX_PANE" automatic-rename off >/dev/null 2>&1 || true
        # Terminal tab title: follow the new name when the start script turned set-titles on.
        if [[ "$(mux show-options -t "$TMUX_PANE" -v set-titles 2>/dev/null)" == "on" ]]; then
            mux set-option -t "$TMUX_PANE" set-titles-string "${NAME//#/##}" >/dev/null 2>&1 || true
        fi
        WIN_MSG=" (window '$WINDOW' renamed too)"
    fi
fi

echo "OK: Chef pane $PANE_ID renamed from '$TITLE' to '$NAME'$WIN_MSG"
exit 0
