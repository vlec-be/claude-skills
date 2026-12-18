# claude-skills
 
Skills to use with your Claude installation. These skills have been authored by Claude Cowork and Claude Code, and are still the result of experimentation. They can easily be modified and adapted to suit your daily work. Note: the following README file may also contain some parts written by AI. 

## Pre-Requisites

Some skills may require some additional tools, especially if you're running an Operating System like Windows.

### PowerShell 7

Install the latest version of PowerShell with WinGet.

```shell
winget install --id Microsoft.PowerShell
```

### PowerShell Multiplexer (psmux)

As the description of the official GitHub says, it's the real **tmux** for Windows. It's not a port, not a wrapper, not a workaround, but a native Windows terminal multiplexer built from the ground up in Rust.

To install it, you can use WinGet as well. 

```shell
winget install psmux
```

Then check if it's installed with:

```shell
tmux -V
```

If you can't use WinGet, there are alternative package managers: Chocolatey, Cargo,...

### Python

Some skills may include Python scripts, so you'll have to install the binaries. 

## Installation 

Clone into `~/.claude/skills` with the following command:

```bash
git clone https://github.com/vlec-be/claude-skills.git ~/.claude/skills
```

You can still clone the repository elsewhere and create symbolic links for the skills you want to use. Let's assume your skills are located in another folder of your home directory (specific to your developments). The command would be something similar as:  

```bash
ln -s ~/dev/claude-skills/a-skill ~/.claude/skills/a-skill
```

**Path order**: the first parameter of the `ln` command is the existing target then the link name.

As an alternative you can also copy the skills manually:

```bash
# Linux / macOS / Git Bash
mkdir -p ~/.claude/skills
cp -r new-pane new-teammate rename-pane rename-chef-pane resize-panes kill-pane ~/.claude/skills/
```

```powershell
# Windows PowerShell
New-Item -ItemType Directory -Force "$HOME\.claude\skills" | Out-Null
Copy-Item -Recurse new-pane, new-teammate, rename-pane, rename-chef-pane, resize-panes, kill-pane "$HOME\.claude\skills\"
```

Or copy them into a project's `.claude/skills/` to share them with that project only. Restart Claude Code to load them, or use `/reload-skills` command.

## Optional configuration

By default _tmux_ reads ` ~/.tmux.conf`.

On Windows, as an alternative you can name the file `.psmux.conf` and put it in **%USERPROFILE%** as it'll read it with that name (fallback behavior). The configuration file should contain options or commands to set some parameters' values.

Example:

```shell
set -g mouse on                  # click between panes, scroll with the mouse wheel
set -g history-limit 50000       # longer scrollback

set -g allow-set-title on                  # programs can overwrite the title.
set -g pane-border-status top              # title bar at the top of each pane.
set -g pane-border-format " #{pane_index}: #{pane_title} "

set -g automatic-rename off      # disable automatic rename.
set -g allow-rename on           # allow renaming the window.
```

See more:

- Linux: [tmux Config](https://tmux.app/config/)
- Windows: [psmux/psmux](https://github.com/psmux/psmux)

## Skills 

| Skill | Command | What it does |
|---|---|---|
| [new-pane](#new-pane) | `/new-pane [name] [h\|v\|window] [--subset=<name>] [--resize=fit\|side\|stack\|grid] [--no-resize] [first prompt...]` | Opens a new, independent Claude Code session in a new pane or window; `--subset=<name>` groups panes in a named window (created on first use, then tiled) |
| [new-teammate](#new-teammate) | `/new-teammate` | Spawns a teammate agent (analyzer, tester, reviewer, developer, documenter) that this session drives as lead |
| [rename-pane](#rename-pane) | `/rename-pane [--sync] [new name...]` | Renames this session's pane (not the main "Chef" one), and optionally the Claude Code session |
| [rename-chef-pane](#rename-chef-pane) | `/rename-chef-pane [--sync-window] <new name>` | Renames the main "Chef" pane (the name always begins with `Chef`), and optionally its window |
| [resize-panes](#resize-panes) | `/resize-panes [h\|v\|t\|fit] [all \| --subset=<name>]` | Gives all panes of the window the same size |
| [kill-pane](#kill-pane) | `/kill-pane` | Closes the pane this session runs in |

## Tips

- Make the pane border titles permanent with `set -g pane-border-status top` and `set -g pane-border-format " #{pane_index}: #{pane_title} "` in `~/.tmux.conf` (Linux/macOS) or `~/.psmux.conf` (Windows).
- Multiplexer prefix is `Ctrl-b`: arrow keys move between panes, `z` zooms, `d` detaches, `x` kills a pane, `w` lists windows.
