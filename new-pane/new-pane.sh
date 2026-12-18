#!/usr/bin/env bash
# Opens a new Claude Code session in a new tmux pane (or window), in a given directory.
# Linux (Ubuntu/Debian, other distros, WSL) and macOS. Used by the "new-pane" Claude Code skill.
#
# --subset <name> opens the pane in the window <name> of this tmux session (created when missing),
# then tiles that window's panes. --layout is ignored with --subset.
#
# Exit codes: 0 OK | 1 error | 2 tmux missing | 3 not running inside tmux
#
# Example:
#   bash new-pane.sh --dir ~/dev/my-project --name PROJ-123 --prompt "Read ticket PROJ-123 and propose a plan"

set -euo pipefail

DIR="$PWD"
NAME=""
TITLE=""
LAYOUT="h"
PROMPT=""
PROMPT_FILE=""
SUBSET=""
FOCUS=0
DETACHED=0
SIDE_SESSION="claude-side"

usage() {
    echo "Usage: $0 [--dir DIR] [--name NAME] [--title TITLE] [--layout h|v|window] [--prompt TEXT | --prompt-file FILE] [--subset NAME] [--focus] [--detached]"
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dir)         DIR="${2:?}"; shift 2 ;;
        --name)        NAME="${2:?}"; shift 2 ;;
        --title)       TITLE="${2:?}"; shift 2 ;;
        --layout)      LAYOUT="${2:?}"; shift 2 ;;
        --prompt)      PROMPT="${2-}"; shift 2 ;;
        --prompt-file) PROMPT_FILE="${2:?}"; shift 2 ;;
        --subset)      SUBSET="${2:?}"; shift 2 ;;
        --focus)       FOCUS=1; shift ;;
        --detached)    DETACHED=1; shift ;;
        -h|--help)     usage; exit 0 ;;
        *)             echo "ERROR: unknown argument: $1"; usage; exit 1 ;;
    esac
done

# --- Checks ------------------------------------------------------------------
if ! command -v tmux >/dev/null 2>&1; then
    hint="install tmux with your package manager"
    if   command -v apt-get >/dev/null 2>&1; then hint="sudo apt-get update && sudo apt-get install -y tmux"
    elif command -v dnf     >/dev/null 2>&1; then hint="sudo dnf install -y tmux"
    elif command -v pacman  >/dev/null 2>&1; then hint="sudo pacman -S --noconfirm tmux"
    elif command -v zypper  >/dev/null 2>&1; then hint="sudo zypper install -y tmux"
    elif command -v brew    >/dev/null 2>&1; then hint="brew install tmux"
    fi
    echo "MISSING_MULTIPLEXER: tmux is not installed. Install with: $hint"
    exit 2
fi
if ! command -v claude >/dev/null 2>&1; then
    echo "ERROR: 'claude' not found on PATH."
    exit 1
fi
case "$LAYOUT" in h|v|window) ;; *) echo "ERROR: --layout must be h, v or window."; exit 1 ;; esac
if [[ ! -d "$DIR" ]]; then
    echo "ERROR: directory not found: $DIR"
    exit 1
fi
DIR="$(cd -- "$DIR" && pwd)"
if [[ -n "$NAME" && ! "$NAME" =~ ^[A-Za-z0-9_-]+$ ]]; then
    echo "ERROR: name '$NAME' may only contain letters, digits, '-' and '_'."
    exit 1
fi
if [[ -n "$SUBSET" && ! "$SUBSET" =~ ^[A-Za-z0-9_-]+$ ]]; then
    echo "ERROR: subset '$SUBSET' may only contain letters, digits, '-' and '_'."
    exit 1
fi
if [[ -n "$SUBSET" && "$DETACHED" -eq 1 ]]; then
    echo "ERROR: --subset and --detached cannot be combined."
    exit 1
fi
if [[ -n "$PROMPT_FILE" ]]; then
    [[ -f "$PROMPT_FILE" ]] || { echo "ERROR: prompt file not found: $PROMPT_FILE"; exit 1; }
    PROMPT="$(cat -- "$PROMPT_FILE")"
fi
if [[ -z "${TMUX:-}" && "$DETACHED" -eq 0 ]]; then
    echo "NOT_IN_TMUX: this Claude session is not running inside tmux, so there is no pane to split. Re-run with --detached to open it in the background tmux session '$SIDE_SESSION', or restart Claude inside tmux."
    exit 3
fi

# --- Launcher run inside the new pane ---------------------------------------
# A small script avoids quoting problems in the tmux command line.
TMPDIR_="${TMPDIR:-/tmp}"
LAUNCHER="$(mktemp "$TMPDIR_/claude-pane-XXXXXX")"
CLAUDE_ARGS=(--teammate-mode tmux)
[[ -n "$NAME" ]] && CLAUDE_ARGS+=(--name "$NAME")

# Pane title shown in the pane border: --title, else the name, else "Claude - <folder>".
[[ -z "$TITLE" ]] && TITLE="${NAME:-Claude - $(basename -- "$DIR")}"

{
    echo '#!/usr/bin/env bash'
    printf 'cd -- %q\n' "$DIR"
    echo 'export CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1'
    # Keep the pane title fixed: stop Claude Code from changing the terminal title, then set ours.
    echo 'export CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1'
    # @title is a pane user option: programs can't overwrite it (unlike pane_title on tmux < 3.5).
    echo 'if [[ -n "${TMUX_PANE:-}" ]]; then'
    printf '    tmux set-option -p -t "$TMUX_PANE" @title %q 2>/dev/null || true\n' "$TITLE"
    printf '    tmux select-pane -t "$TMUX_PANE" -T %q 2>/dev/null || true\n' "$TITLE"
    echo '    tmux set-option -p -t "$TMUX_PANE" allow-set-title off 2>/dev/null || true   # tmux >= 3.5'
    echo 'fi'
    printf 'printf "\\033[32m%%s\\033[0m\\n" %q\n' "Claude session${NAME:+ $NAME} starting in: $DIR"
    if [[ -n "$PROMPT" ]]; then
        PROMPT_PATH="$LAUNCHER.prompt"
        printf '%s' "$PROMPT" > "$PROMPT_PATH"
        printf 'claude'; printf ' %q' "${CLAUDE_ARGS[@]}"; printf ' "$(cat -- %q)"\n' "$PROMPT_PATH"
    else
        printf 'claude'; printf ' %q' "${CLAUDE_ARGS[@]}"; echo
    fi
    # Keep the pane open with a shell after Claude exits.
    echo 'exec "${SHELL:-bash}" -l'
} > "$LAUNCHER"
chmod +x "$LAUNCHER"
PANE_CMD="bash $(printf '%q' "$LAUNCHER")"

# Show pane titles in the pane borders (running tmux server only; see SKILL.md to make it permanent).
# The format prefers the fixed @title and falls back to the normal pane title.
BORDER_FORMAT=' #{pane_index}: #{?@title,#{@title},#{pane_title}} '
BORDER="$(tmux show-options -gv pane-border-status 2>/dev/null || true)"
if [[ -z "$BORDER" || "$BORDER" == "off" ]]; then
    tmux set-option -g pane-border-status top 2>/dev/null || true
fi
if [[ "$(tmux show-options -gv pane-border-format 2>/dev/null || true)" != *"@title"* ]]; then
    tmux set-option -g pane-border-format "$BORDER_FORMAT" 2>/dev/null || true
fi

# --- Open the pane / window ---------------------------------------------------
if [[ "$DETACHED" -eq 1 ]]; then
    WIN_NAME="${NAME:-claude}"
    if tmux has-session -t "$SIDE_SESSION" 2>/dev/null; then
        tmux new-window -d -t "$SIDE_SESSION:" -n "$WIN_NAME" -c "$DIR" "$PANE_CMD"
    else
        tmux new-session -d -s "$SIDE_SESSION" -n "$WIN_NAME" -c "$DIR" "$PANE_CMD"
    fi
    echo "OK: opened Claude Code${NAME:+ '$NAME'} in $DIR, in the background tmux session '$SIDE_SESSION' (window '$WIN_NAME'). Attach with: tmux attach -t $SIDE_SESSION"
    exit 0
fi

# --subset: a named window of this session; split it when it exists, else create it.
ARGS=()
SUBSET_EXISTS=0
if [[ -n "$SUBSET" ]]; then
    SESSION="$(tmux display-message -p -t "${TMUX_PANE:-}" '#{session_name}')"
    if tmux list-windows -t "$SESSION" -F '#{window_name}' | grep -qxF -- "$SUBSET"; then
        SUBSET_EXISTS=1
        ARGS=(split-window -t "$SESSION:$SUBSET")
    else
        ARGS=(new-window -t "$SESSION:" -n "$SUBSET")
    fi
else
    case "$LAYOUT" in
        window) ARGS=(new-window); [[ -n "$NAME" ]] && ARGS+=(-n "$NAME") ;;
        v)      ARGS=(split-window -v) ;;
        *)      ARGS=(split-window -h) ;;
    esac
    [[ "$LAYOUT" != "window" && -n "${TMUX_PANE:-}" ]] && ARGS+=(-t "$TMUX_PANE")  # split *this* session's pane
fi
[[ "$FOCUS" -eq 0 ]] && ARGS+=(-d)                                          # keep focus on the main session
ARGS+=(-c "$DIR" "$PANE_CMD")

if ! tmux "${ARGS[@]}"; then
    echo "ERROR: tmux failed. Command: tmux ${ARGS[*]}"
    exit 1
fi

[[ "$SUBSET_EXISTS" -eq 1 ]] && tmux select-layout -t "$SESSION:$SUBSET" tiled 2>/dev/null || true

if [[ -n "$SUBSET" ]]; then
    if [[ "$SUBSET_EXISTS" -eq 1 ]]; then WHERE="new pane in subset '$SUBSET' (tiled)"; else WHERE="new subset (window) '$SUBSET'"; fi
elif [[ "$LAYOUT" == "window" ]]; then WHERE="new window"; else WHERE="new pane ($LAYOUT split)"; fi
echo "OK: opened a $WHERE${NAME:+ named '$NAME'} titled '$TITLE', running Claude Code in $DIR"
