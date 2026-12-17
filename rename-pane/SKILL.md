---
name: rename-pane
description: Rename the tmux (Linux/macOS) or psmux (Windows) pane this Claude Code session runs in. Refused in the main "Chef" session (Chef, Chef-2, ...), allowed in sub-panes (new-pane sessions, teammates). With --sync it also renames this Claude Code session (/rename) to the same name. Does nothing outside tmux/psmux; when the session runs outside its pane while psmux/tmux runs, it offers to respawn the conversation into the pane. Use when the user asks to rename/retitle this pane or session, or "rename-pane".
argument-hint: "[--sync] [new name...]"
allowed-tools: Bash(bash *rename-pane.sh:*), Bash(pwsh *rename-pane.ps1:*), Bash(powershell *rename-pane.ps1:*), Bash(echo:*), Bash(tmux list-sessions:*), Bash(tmux list-panes:*), Bash(tmux display-message:*)
---

# rename-pane

Rename the multiplexer pane **this** Claude Code session runs in, and optionally the Claude Code session itself.

- Works with tmux (Linux, macOS, WSL) and psmux (Windows).
- **Outside tmux/psmux it does nothing.**
- **The main session ("Chef", or "Chef-2", "Chef-3"... for the sessions started alongside) can't be renamed.** Only sub-panes can (sessions opened with `new-pane`, teammate panes, and so on).

## Inputs (from `$ARGUMENTS` or the user's request)

Called as `/rename-pane [--sync] [name...]`:

- **--sync** (optional, first or last argument): also rename this Claude Code session to the same name, the same as typing `/rename <name>`. Claude Code shows that name in `/resume`, and other sessions can reach the session with `@<name>`.
- **name**: the rest of the arguments. Up to 50 characters: letters, digits, spaces and `. _ - : / ( ) + @`. It must not begin with `Chef` (any casing): that prefix is reserved for the main session. Don't pick such a name yourself.
  - If no name is given, choose a short name (2 to 4 words, or a ticket key such as `PROJ-1234`) that sums up what this session is working on, the way `/rename` does with no arguments.
  - With `--sync`, prefer a name without spaces (`PROJ-1234-review`), so `@<name>` works without quotes. Use spaces only if the user typed them.

Don't ask questions unless the request truly can't be understood.

## 1. Check that we're inside a multiplexer (do this first)

Both tmux and psmux set `TMUX` and `TMUX_PANE` in every pane.

- Bash / Git Bash: `echo "$TMUX_PANE"`
- PowerShell: `$env:TMUX_PANE`

If it is empty, check step 1b first. When 1b does not apply, **do nothing**: no scripts, no other tmux commands, no install suggestions. Reply `Not running inside tmux/psmux: nothing to rename.` and stop.

The scripts check this again and exit with code `3`.

## 1b. Session running outside its pane (respawn fix)

`TMUX_PANE` can be empty while a multiplexer runs: this Claude process was started outside any pane, typically a copy launched with `--resume ... --fork-session` by another program. It inherits `PSMUX_SESSION` but not `TMUX` / `TMUX_PANE`. A running process can't be moved into a pane, and `/exit` may not stop it, so the fix is to start a copy of this conversation in the pane.

Use this fix only when all of these hold: `TMUX_PANE` is empty, `tmux list-sessions` answers (or `PSMUX_SESSION` is set), and `CLAUDE_CODE_SESSION_ID` is set. Otherwise keep the reply of step 1.

1. **Pick the target pane.** List them: `tmux list-panes -a -F '#{session_name} #{pane_id} #{pane_title} role=#{@claude-role}'`.
   - The pane the user names. Otherwise ask which one, listing the sub-panes (not the Chef pane, whose `role` is `chef`).
   - On psmux, pane ids repeat per session (`%1` exists in every session) and `-t %1` goes to the session in `PSMUX_TARGET_SESSION` / `PSMUX_SESSION`. Check the target first: `tmux display-message -p -t <pane> '#{session_name} #{pane_id} #{pane_title}'`.
2. **Ask before running** (AskUserQuestion, header `Respawn`): the command stops the Claude session now running in that pane. Its conversation stays on disk and `claude --resume` reopens it. Options: `Respawn <session> <pane> (<title>)` and `Cancel`. On `Cancel`, reply in one line that nothing changed.
3. **Run** (Bash; in PowerShell use `$env:CLAUDE_CODE_SESSION_ID`):

   ```bash
   tmux respawn-pane -k -t <pane> "claude --resume $CLAUDE_CODE_SESSION_ID --fork-session --teammate-mode tmux"
   ```

   `--fork-session` gives the copy its own session id, so the two processes never write to the same conversation file. Add `--permission-mode <mode>` when this session does not run in the default mode (for example `--permission-mode auto`).
4. **Report and stop**: the conversation now continues in `<pane>`; the user closes the old window and runs `/rename-pane` again from that pane. Don't rename anything from the current session.

## 2. Run the script for this OS

Use the platform from your environment info, not the shell. On Windows, Claude Code's Bash tool is Git Bash, but use the PowerShell script.

The skill folder is `${CLAUDE_SKILL_DIR}`. If that is not expanded, use `~/.claude/skills/rename-pane`, which on Windows is `$HOME\.claude\skills\rename-pane`.

**Linux / macOS (tmux):**

```bash
bash "${CLAUDE_SKILL_DIR}/rename-pane.sh" --name "<name>" [--sync]
```

**Windows (psmux):** use `pwsh`. If it's missing, `powershell` (5.1) also works.

```bash
pwsh -NoProfile -ExecutionPolicy Bypass -File "${CLAUDE_SKILL_DIR}/rename-pane.ps1" -Name "<name>" [-Sync]
```

`--check` / `-Check` only reports whether this pane is `SUB` or `CHEF`. It changes nothing.

## 3. Handle the result

The script prints one status line:

| Exit code | Meaning | What to do |
|---|---|---|
| `0` (`OK: ...`) | Pane renamed. With `--sync`, the session rename is scheduled. | Report it (step 4). |
| `3` (`NOT_IN_TMUX`) | Not inside tmux/psmux | Apply step 1b when it fits; otherwise reply `Not running inside tmux/psmux: nothing to rename.` |
| `5` (`CHEF_REFUSED`) | This is the main Chef session | Say that the main session can't be renamed here, only sub-panes, and that `/rename-chef-pane <name>` renames the Chef. Don't retry. Don't rename it any other way (no `select-pane -T`, no `/rename`). |
| `2` (`MISSING_MULTIPLEXER`) | `TMUX` is set, but neither tmux nor psmux is on PATH | Show the line. |
| `1` (`ERROR: ...`) | Invalid name or tmux error | Show the error. For an invalid name, suggest a valid one. |

## 4. Report back, then stop

Reply in **one short line**, for example `Pane renamed to "PROJ-1234-review".`

With `--sync`, add: `This session is renamed too (/rename) in a few seconds.`

**With `--sync`, end your turn right after that line.** Don't run any more tools.

The script waits about 3 seconds, then types `/rename <name>` and Enter into this pane. That only works once Claude Code is idle and waiting for input. If the user's turn is still running, or they have half-typed text in the prompt, the command can be queued or mixed in with their text. If that happens, they can type `/rename <name>` themselves.

## How the main (Chef) session is detected

`Start-ClaudeAgents.ps1` / `start-claude-agents.sh` start the main session in window **`Chef`**, with pane title **`Chef's Main session`** and pane option `@claude-role` = `chef`. A session started alongside (`[N]`, tmux session `agents-2`, `agents-3`...) gets window **`Chef-2`**, **`Chef-3`**... and pane title `Chef's Main session (agents-2)`. A pane counts as Chef if **any** of these is true:

1. the pane option `@claude-role` is `chef` (set by the start scripts; by hand: `tmux set-option -p @claude-role chef`),
2. its title starts with `Chef's Main session`,
3. it is in the window `Chef` or `Chef-<n>` and is the oldest pane of that window (the one the start script created; panes split from it are newer).

Names that begin with `Chef`, in any casing (`Chef`, `chef-review`, `CHEF 2`...), are refused for sub-panes too: they belong to the main session, which `rename-chef-pane` renames.

If you changed the defaults (`-ClaudeName` / `-WindowName`), set `CLAUDE_CHEF_TITLE` / `CLAUDE_CHEF_WINDOW` to match.

## Notes

- The script turns off title changes from programs for this pane (`allow-set-title off`), so Claude Code doesn't overwrite the new title.
  - On tmux it also sets `@title`, which the border format from `new-pane` / `start-claude-agents.sh` shows first.
  - It turns pane border titles on if they are off.
- If the pane is the only one in its window (a `new-pane ... window` session), the window is renamed too.
- To rename by hand: `tmux select-pane -t "$TMUX_PANE" -T "<name>"`, and `/rename <name>` in Claude Code.
