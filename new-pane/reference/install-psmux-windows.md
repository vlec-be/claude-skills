# psmux on Windows: what it is and how to install it

## What is psmux?

**psmux** is a terminal multiplexer for Windows: a native alternative to **tmux**, written in Rust and built for PowerShell and Windows Terminal. No WSL or Linux needed.

A terminal multiplexer lets you:

- split one terminal window into several **panes** (each running its own shell or program),
- group panes into **windows** and **sessions**,
- **detach** from a session and **reattach** later, with everything still running in the background.

psmux installs three identical commands: `psmux`, `pmux` and **`tmux`**, so normal tmux commands, key bindings and most `.tmux.conf` settings work.

### Why we use it here

Claude Code's **agent teams** feature can open each teammate (sub-agent) in its own tmux pane. Claude detects tmux through the `TMUX` environment variable and splits panes with `split-window` / `send-keys`. psmux supports this on Windows, so you get:

- one **lead** Claude session (the orchestrator) where you type your main requests,
- one pane per **teammate**, where you can watch it work and talk to it directly.

## Requirements

- Windows 10 or 11
- **PowerShell 7+** (required by the new-pane skill). Check with `$PSVersionTable.PSVersion`. Install with:

  ```powershell
  winget install --id Microsoft.PowerShell
  ```

- Windows Terminal (recommended, not mandatory)

## Installation

Pick **one** method:

| Method | Command |
|---|---|
| WinGet (simplest) | `winget install psmux`  (or `winget install marlocarlo.psmux`) |
| Chocolatey | `choco install psmux` |
| Scoop | `scoop bucket add extras` then `scoop install psmux` |
| Cargo (Rust) | `cargo install psmux` |
| Manual | Download the `.zip` from https://github.com/psmux/psmux/releases and add the folder to your `PATH` |

Then **open a new terminal** (so `PATH` is refreshed) and check:

```powershell
tmux -V
```

## Basic configuration (optional)

psmux reads `~/.psmux.conf` (that is, `C:\Users\<you>\.psmux.conf`). It also reads `~/.tmux.conf` if there is no `.psmux.conf`. A useful start:

```tmux
set -g mouse on            # click between panes, scroll with the mouse wheel
set -g history-limit 50000 # longer scrollback
```

By default psmux also adds `--teammate-mode tmux` to the `claude` command inside its panes, so agent teams open in split panes.

## Use with Claude Code agent teams

1. Enable agent teams in `~/.claude/settings.json`:

   ```json
   {
     "env": { "CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS": "1" },
     "teammateMode": "tmux"
   }
   ```

2. Start it with the script `claude-tmux/Start-ClaudeAgents.cmd` of the [claude-tools](https://github.com/vlec-be/claude-tools) repository (or `.ps1`). The script also starts in `%CLAUDE_AGENTS_ROOT%`, so set that variable to your dev folder; without it, the script starts in your home folder. To start by hand instead:

   ```powershell
   tmux new -s agents
   claude --teammate-mode tmux
   ```

3. Ask Claude to create a team, for example: *"Create a team of 3 teammates: one refactors X, one writes tests, one reviews."*

## Everyday commands

The prefix is **`Ctrl-b`**: press it, release, then press the next key.

| Action | Command / keys |
|---|---|
| List sessions | `tmux ls` |
| Attach to a session | `tmux attach -t agents` |
| Pick a session from a list | `Ctrl-b s` |
| Tree of sessions, windows and panes | `Ctrl-b w` |
| Show pane numbers / jump to one | `Ctrl-b q`, then the number |
| Move between panes | `Ctrl-b` + arrow keys |
| Zoom a pane (toggle) | `Ctrl-b z` |
| Detach (keep running) | `Ctrl-b d` |
| Kill the current pane | `Ctrl-b x` |
| Kill one session | `tmux kill-session -t agents` |
| Kill everything | `tmux kill-server` |
| Force-stop if hung | `Stop-Process -Name psmux -Force` |

## Troubleshooting

- **`tmux` not found:** open a new terminal after installing, or check that the install folder is in `PATH`.
- **Scripts blocked:** check `Get-ExecutionPolicy -List`. A company Group Policy can't be bypassed; ask IT.
- **Teammates do not open in panes:** make sure `claude` is started *inside* a psmux session, and with `--teammate-mode tmux`.
- **New sessions open in an old folder:** a psmux server that is still running can keep its original folder. Run `tmux kill-server` and start again.

## Links

- psmux: https://github.com/psmux/psmux
- psmux and Claude Code: https://docs.rs/crate/psmux/latest/source/docs/claude-code.md
- Claude Code agent teams: https://code.claude.com/docs/en/agent-teams
