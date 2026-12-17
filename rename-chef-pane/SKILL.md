---
name: rename-chef-pane
description: Rename the main "Chef" tmux (Linux/macOS) or psmux (Windows) pane this Claude Code session runs in. The current pane title must already contain "Chef"; the new name always begins with "Chef" (added when missing). With --sync-window it also renames the window, when config.json allows it. Does nothing outside tmux/psmux; when the session runs outside its pane while psmux/tmux runs, it offers to respawn the conversation into the Chef pane. Use when the user asks to rename the Chef / main session pane, or "rename-chef-pane".
argument-hint: "[--sync-window] <new name>"
allowed-tools: Bash(bash *rename-chef-pane.sh:*), Bash(pwsh *rename-chef-pane.ps1:*), Bash(powershell *rename-chef-pane.ps1:*), Bash(echo:*), Bash(tmux list-sessions:*), Bash(tmux list-panes:*), Bash(tmux display-message:*)
---

# rename-chef-pane

Rename the main **Chef** pane this Claude Code session runs in (the pane started by `Start-ClaudeAgents` / `start-claude-agents.sh`), and optionally its window.

`rename-pane` refuses the Chef pane; this skill is its counterpart for the Chef only.

## Inputs (from `$ARGUMENTS` or the user's request)

Called as `/rename-chef-pane [--sync-window] <name>`:

- **name** (required): the new pane title. Pass it as the user typed it: the script adds the `Chef` prefix when it is missing (`Energy` becomes `Chef Energy`, `chef energy` becomes `Chef energy`, `Chef-2 Telco` stays as is). Don't ask about the prefix and don't add it yourself. Up to 50 characters with the prefix: letters, digits, spaces and `. _ - : / ( ) + @ '`.
  - If no name is given, ask for it in one short line. Don't invent one.
- **--sync-window** (optional, first or last argument): also rename the window to the same name. Applied only when `allow_window_sync` is `true` in the skill's `config.json` (default `true`). When the config forbids it, the pane is still renamed and the script says the window was left as is.

Conditions, all checked by the script:

1. this Claude session runs inside tmux / psmux,
2. the current pane title already contains `Chef` (so only a Chef pane can be renamed),
3. the new name begins with `Chef` (the script adds it when missing),
4. the new name is not already used by another pane title or window name, in any session (case ignored). If it is, the script stops with exit code `7` and you ask the user (step 3). `--force` / `-Force` skips this check, only after the user chose to continue.

## 1. Check that we're inside a multiplexer (do this first)

- Bash / Git Bash: `echo "$TMUX_PANE"`
- PowerShell: `$env:TMUX_PANE`

If it is empty, check step 1b first. When 1b does not apply, **do nothing**: reply `Not running inside tmux/psmux: nothing to rename.` and stop. The scripts check this again and exit with code `3`.

## 1b. Session running outside its pane (respawn fix)

`TMUX_PANE` can be empty while a multiplexer runs: this Claude process was started outside any pane, typically a copy launched with `--resume ... --fork-session` by another program. It inherits `PSMUX_SESSION` but not `TMUX` / `TMUX_PANE`. A running process can't be moved into a pane, and `/exit` may not stop it, so the fix is to start a copy of this conversation in the pane.

Use this fix only when all of these hold: `TMUX_PANE` is empty, `tmux list-sessions` answers (or `PSMUX_SESSION` is set), and `CLAUDE_CODE_SESSION_ID` is set. Otherwise keep the reply of step 1.

1. **Pick the target pane.** List them: `tmux list-panes -a -F '#{session_name} #{pane_id} #{pane_title} role=#{@claude-role}'`.
   - The Chef pane (`role` = `chef`) of the session in `PSMUX_SESSION`. On tmux, or when several sessions have a Chef pane, take the one the user names, or ask.
   - On psmux, pane ids repeat per session (`%1` exists in every session) and `-t %1` goes to the session in `PSMUX_TARGET_SESSION` / `PSMUX_SESSION`. Check the target first: `tmux display-message -p -t <pane> '#{session_name} #{pane_id} #{pane_title}'`.
2. **Ask before running** (AskUserQuestion, header `Respawn`): the command stops the Claude session now running in that pane. Its conversation stays on disk and `claude --resume` reopens it. Options: `Respawn <session> <pane> (<title>)` and `Cancel`. On `Cancel`, reply in one line that nothing changed.
3. **Run** (Bash; in PowerShell use `$env:CLAUDE_CODE_SESSION_ID`):

   ```bash
   tmux respawn-pane -k -t <pane> "claude --resume $CLAUDE_CODE_SESSION_ID --fork-session --teammate-mode tmux"
   ```

   `--fork-session` gives the copy its own session id, so the two processes never write to the same conversation file. Add `--permission-mode <mode>` when this session does not run in the default mode (for example `--permission-mode auto`).
4. **Report and stop**: the conversation now continues in `<pane>`; the user closes the old window and runs `/rename-chef-pane` again from that pane. Don't rename anything from the current session.

## 2. Run the script for this OS

Use the platform from your environment info, not the shell. On Windows, Claude Code's Bash tool is Git Bash, but use the PowerShell script.

The skill folder is `${CLAUDE_SKILL_DIR}`. If that is not expanded, use `~/.claude/skills/rename-chef-pane`, which on Windows is `$HOME\.claude\skills\rename-chef-pane`.

**Linux / macOS (tmux):**

```bash
bash "${CLAUDE_SKILL_DIR}/rename-chef-pane.sh" --name "<name>" [--sync-window] [--force]
```

**Windows (psmux):** use `pwsh`. If it's missing, `powershell` (5.1) also works.

```bash
pwsh -NoProfile -ExecutionPolicy Bypass -File "${CLAUDE_SKILL_DIR}/rename-chef-pane.ps1" -Name "<name>" [-SyncWindow] [-Force]
```

## 3. Handle the result

The script prints one status line:

| Exit code | Meaning | What to do |
|---|---|---|
| `0` (`OK: ...`) | Pane renamed (and the window, or a note that the config forbids it) | Report it in one line, with the final name from the output. |
| `3` (`NOT_IN_TMUX`) | Not inside tmux/psmux | Apply step 1b when it fits; otherwise reply `Not running inside tmux/psmux: nothing to rename.` |
| `7` (`NAME_IN_USE`) | The final name is already used by another pane or window (the line says where) | Warn the user and ask what to do (below). Never add `--force` without their answer. |
| `6` (`NOT_CHEF`) | The current pane title doesn't contain `Chef` | Say this skill only renames the Chef pane; for a sub-pane, use `/rename-pane`. Don't retry. |
| `2` (`MISSING_MULTIPLEXER`) | `TMUX` is set, but neither tmux nor psmux is on PATH | Show the line. |
| `1` (`ERROR: ...`) | Invalid name or tmux error | Show the error. For an invalid name, suggest a valid one. |

**Name already in use (exit `7`).** Ask with AskUserQuestion: one question, header `Name in use`, "`<final name>` is already used by <where, from the output>. What do you want to do?", with these options:

- `Another name`: ask for the new name (the free-text "Other" answer can carry it directly), then run the script again with it, without `--force`. The `Chef` prefix is still added when missing.
- `Continue with this name`: run the same command again with `--force` / `-Force`.
- `Cancel`: change nothing, reply in one line that the pane was not renamed.

If AskUserQuestion isn't available, ask in one short line: `<final name> is already used by <where>: [n] another name / [c] continue anyway / [x] cancel?`

Reply in **one short line**, for example `Chef pane renamed to "Chef Energy" (window too).`

## Notes

- The script sets the pane option `@claude-role` to `chef` before renaming, so `rename-pane` and the other sub-pane skills still recognise the Chef under its new name.
- It turns off title changes from programs for this pane (`allow-set-title off`) and sets `@title`, so Claude Code doesn't overwrite the new title.
- With the window renamed, `automatic-rename` is turned off. When the session shows its name in the terminal tab (`set-titles on`, set by the start scripts), the tab title follows the new name.
- The Claude Code session name (`/resume`, `@<name>`) is not changed: type `/rename <name>` for that.
- `config.json` belongs to the skill folder: edit it (in `~/.claude/skills/rename-chef-pane` once copied user-wide) to forbid window renames.
