---
name: kill-pane
description: Close the tmux (Linux) or psmux (Windows) pane this Claude Code session runs in. Only when the user explicitly asks to kill or close the pane. When the session runs outside its pane while psmux/tmux runs, it closes only the pane the user picks.
disable-model-invocation: true
allowed-tools: Bash(tmux kill-pane:*), Bash(psmux kill-pane:*), Bash(nohup:*), Bash(command -v:*), Bash(echo:*), Bash(tmux list-sessions:*), Bash(tmux list-panes:*), Bash(tmux display-message:*)
---

# Kill the current pane

This closes the multiplexer pane Claude Code is running in, which ends this session. Run it only when the user explicitly invoked /kill-pane or clearly asked for it.

## 1. Check that we're inside a multiplexer

Both tmux and psmux set `TMUX` and `TMUX_PANE` in every pane.

- Bash / Git Bash: `echo "$TMUX_PANE"`
- PowerShell: `$env:TMUX_PANE`

If it is empty, check step 1b first. When 1b does not apply, tell the user this session isn't running inside tmux or psmux and stop. Never fall back to a bare `kill-pane` without `-t`: that could close a different pane.

## 1b. Session running outside its pane

`TMUX_PANE` can be empty while a multiplexer runs: this Claude process was started outside any pane, typically a copy launched with `--resume ... --fork-session` by another program. It inherits `PSMUX_SESSION` but not `TMUX` / `TMUX_PANE`. Then no pane holds this session, and closing a pane closes another session, not this one.

Use this step only when `TMUX_PANE` is empty, `tmux list-sessions` answers (or `PSMUX_SESSION` is set), and `CLAUDE_CODE_SESSION_ID` is set. Otherwise keep the reply of step 1.

1. **Say it in one line**: this session runs outside any pane, so `/kill-pane` cannot close it; `/exit` or closing its window ends it.
2. **Pick the pane to close**, only if the user wants one closed: the pane they name, otherwise list them with `tmux list-panes -a -F '#{session_name} #{pane_id} #{pane_title} role=#{@claude-role}'` and ask. On psmux, pane ids repeat per session (`%1` exists in every session) and `-t %1` goes to the session in `PSMUX_TARGET_SESSION` / `PSMUX_SESSION`. Check the target first: `tmux display-message -p -t <pane> '#{session_name} #{pane_id} #{pane_title}'`.
3. **Ask before closing** (AskUserQuestion, header `Kill pane`): closing the pane stops the Claude session running in it; its conversation stays on disk and `claude --resume` reopens it. Options: `Close <session> <pane> (<title>)` and `Cancel`.
4. **Close it** without delay, since it is not this session's pane: `"$MUX" kill-pane -t <pane>` (binary from step 2). Report it in one line and stop.

To bring this conversation into a pane instead, use step 1b of `rename-pane` (`tmux respawn-pane -k ... claude --resume $CLAUDE_CODE_SESSION_ID --fork-session`).

## 2. Pick the binary

- Windows (psmux): prefer `psmux`. It also ships `tmux` and `pmux` aliases, so `tmux` works if `psmux` isn't on PATH.
- Linux / macOS: `tmux`.

In Bash this one-liner covers both:
`MUX=$(command -v psmux || command -v tmux)`

If neither is found, tell the user and stop.

## 3. Say goodbye, then kill with a short delay

Write a one-line goodbye first. Nothing after the kill will be seen.

Then run the kill detached, with a 1-second delay so this turn can finish:

**Bash (Linux, macOS, Git Bash on Windows):**
```bash
MUX=$(command -v psmux || command -v tmux); nohup sh -c "sleep 1; \"$MUX\" kill-pane -t \"$TMUX_PANE\"" >/dev/null 2>&1 &
```

**PowerShell (Windows):**
```powershell
$mux = (Get-Command psmux, tmux -ErrorAction SilentlyContinue | Select-Object -First 1).Source
Start-Process -WindowStyle Hidden -FilePath pwsh -ArgumentList '-NoProfile','-Command',"Start-Sleep 1; & '$mux' kill-pane -t '$env:TMUX_PANE'"
```

Do nothing after this command.
