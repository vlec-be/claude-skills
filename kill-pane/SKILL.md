---
name: kill-pane
description: Close the tmux (Linux) or psmux (Windows) pane this Claude Code session runs in. Only when the user explicitly asks to kill or close the pane.
disable-model-invocation: true
allowed-tools: Bash(tmux kill-pane:*), Bash(psmux kill-pane:*), Bash(nohup:*), Bash(command -v:*), Bash(echo:*)
---

# Kill the current pane

This closes the multiplexer pane Claude Code is running in, which ends this session. Run it only when the user explicitly invoked /kill-pane or clearly asked for it.

## 1. Check that we're inside a multiplexer

Both tmux and psmux set `TMUX` and `TMUX_PANE` in every pane.

- Bash / Git Bash: `echo "$TMUX_PANE"`
- PowerShell: `$env:TMUX_PANE`

If it is empty, tell the user this session isn't running inside tmux or psmux and stop. Never fall back to a bare `kill-pane` without `-t`: that could close a different pane.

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
