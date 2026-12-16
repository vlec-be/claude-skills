---
name: rename-chef-pane
description: Rename the main "Chef" tmux (Linux/macOS) or psmux (Windows) pane this Claude Code session runs in. The current pane title must already contain "Chef"; the new name always begins with "Chef" (added when missing). With --sync-window it also renames the window, when config.json allows it. Does nothing outside tmux/psmux. Use when the user asks to rename the Chef / main session pane, or "rename-chef-pane".
argument-hint: "[--sync-window] <new name>"
allowed-tools: Bash(bash *rename-chef-pane.sh:*), Bash(pwsh *rename-chef-pane.ps1:*), Bash(powershell *rename-chef-pane.ps1:*), Bash(echo:*)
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

If it is empty, **do nothing**: reply `Not running inside tmux/psmux: nothing to rename.` and stop. The scripts check this again and exit with code `3`.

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
| `3` (`NOT_IN_TMUX`) | Not inside tmux/psmux | Reply `Not running inside tmux/psmux: nothing to rename.` |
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
