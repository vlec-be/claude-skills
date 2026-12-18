---
name: new-pane
description: Open a new, independent Claude Code session in a new tmux pane (or window), in the same directory as the current session. Works on Linux/macOS (tmux) and Windows (psmux), and offers to install the multiplexer if it is missing. Use when the user asks to open a new pane, start another/side Claude session, spin up a parallel session, or "new-pane", optionally with a name and a first prompt.
argument-hint: "[name] [h|v|window] [--subset=<name>] [--resize=fit|side|stack|grid] [--no-resize] [first prompt...]"
---

# new-pane

Start a new Claude Code session next to this one, in a new tmux pane, working in the **same directory as this main session**.

The new session is a full, independent Claude Code session (not a teammate):

- the user can click into the pane and talk to it,
- it can start its own sub-agents,
- when given a name, other sessions can reach it with `@<name>` (cross-session messaging).

## Inputs (from `$ARGUMENTS` or the user's request)

- **name** (optional): a short label such as `PROJ-123` or `review`. Letters, digits, `-` and `_` only. Used as the session name (`claude --name`) and the window name.
- **title** (optional): text shown in the pane's top border. Default: the name, otherwise `Claude - <folder>`. Pass `--title` / `-Title` only when the user asks for a title different from the name.
- **layout** (optional): `h` = side by side (default), `v` = stacked, `window` = new tmux window (tab) instead of a pane.
- **subset** (optional): `--subset=<name>`. Letters, digits, `-` and `_` only (`[A-Za-z0-9_-]`), no spaces: otherwise reply `Subset name "<name>" may only contain letters, digits, '-' and '_'.` and stop (the script refuses it too, exit 1). Opens the pane in the tmux window `<name>` of this session (a "subset" of panes, one tab in the status bar), for example `Tickets` or `Reviews`. The first call creates the window; the next ones split it and tile its panes. Layout is ignored. Not with `--detached`.
- **first prompt** (optional): text the new session starts with.
- **focus** (optional): only if the user asks to switch to the new pane. Otherwise focus stays here.
- **resize** (optional): `--resize=<mode>`, with `<mode>` one of the values of the Step 5 table (`fit`, `side`, `stack`, `grid` and their aliases, case-insensitive). Open the pane, then resize the panes with that mode without asking (Step 5). An unknown mode: warn in one line and ask as usual.
- **no-resize** (optional): `--no-resize` (also `no-resize`, `noresize`, or "don't resize" / "without resizing" in the request). Open the pane and skip Step 5: no resize question, layout left as is.
  - **`--no-resize` wins over `--resize=<mode>`.** When both are given, warn in one line (`--no-resize and --resize=<mode> both given: --no-resize wins, panes not resized.`), then don't resize and don't ask.
- `--resize` and `--no-resize` are skill options only; don't pass them to the script.

Use the defaults when the request is unclear. Don't ask questions unless the intent truly can't be guessed.

## Step 1: Pick the script for this OS

Use the platform from your environment info, not the shell. On Windows, Claude Code's Bash tool is Git Bash, but the Windows script must still be used.

| Platform | Multiplexer | Script |
|---|---|---|
| `linux` (Ubuntu/Debian, other distros, WSL) | `tmux` | `new-pane.sh` |
| `darwin` (macOS) | `tmux` | `new-pane.sh` |
| `win32` (native Windows) | `psmux` (provides the `tmux` command) + **PowerShell 7** | `new-pane.ps1` |

The skill folder is `${CLAUDE_SKILL_DIR}`. If that is not expanded, use `~/.claude/skills/new-pane`, which on Windows is `$HOME\.claude\skills\new-pane`.

## Step 2: Run it

Use this session's **primary working directory** (the folder Claude Code was started in, from your environment info), not a folder you `cd`'d into later.

**Linux / macOS:**

```bash
bash "${CLAUDE_SKILL_DIR}/new-pane.sh" --dir "<main session directory>" [--name "<name>"] [--title "<title>"] [--layout h|v|window] [--subset "<subset>"] [--prompt "<first prompt>"] [--focus]
```

**Windows:** PowerShell 7 is required. First check it with `pwsh -v`.

- If `pwsh` is missing, go to **Installing PowerShell 7 (Windows)** below.
- You can also run the script with `powershell` (5.1). It then reports the missing `pwsh` with exit code `4`.

Then run, from Git Bash or PowerShell:

```bash
pwsh -NoProfile -ExecutionPolicy Bypass -File "${CLAUDE_SKILL_DIR}/new-pane.ps1" -Dir "<C:\main\session\directory>" [-Name "<name>"] [-Title "<title>"] [-Layout h|v|window] [-Subset "<subset>"] [-Prompt "<first prompt>"] [-Focus]
```

For a long or multi-line first prompt, write it to a temporary file and pass `--prompt-file <path>` (Linux/macOS) or `-PromptFile <path>` (Windows) instead.

## Step 3: Handle the result

The script prints one status line and exits with:

| Exit code | Meaning | What to do |
|---|---|---|
| `0` (`OK: ...`) | Pane opened | Report it (see Step 4). |
| `2` (`MISSING_MULTIPLEXER`) | tmux/psmux not installed | Go to **Installing the multiplexer** below. |
| `3` (`NOT_IN_TMUX`) | This Claude session doesn't run inside tmux/psmux, so there is no pane to split | Explain this, then offer two choices: (a) open the session in a separate background tmux session by re-running the script with `--detached` / `-Detached`; the user then attaches with `tmux attach -t claude-side`, or (b) restart this Claude session inside tmux (`tmux new -s agents`, then `claude`). On Windows, `Start-ClaudeAgents.cmd` does this if the user has it. |
| `4` (`MISSING_PWSH`, Windows only) | PowerShell 7 not installed | Go to **Installing PowerShell 7 (Windows)** below. |
| `1` (`ERROR: ...`) | Anything else | Show the error line and suggest a fix. |

## Step 4: Report back

Reply in one or two lines: what was opened (pane or window, name, directory) and how to get there.

- Pane: `Ctrl-b` + arrow keys.
- Window: `Ctrl-b w` or `Ctrl-b <number>`.
- Subset: the window `<subset>` in the status bar, `Ctrl-b <number>`.

If a name was given, mention it can be reached with `@<name>`.

## Step 5: Offer to resize the panes

**When:** only after a pane was **split** into the current window (layout `h` or `v`, exit code `0`). Skip this step for `window`, `--subset` and `--detached` / `-Detached`, because those add no pane to this window (a subset is tiled by the script). Skip it silently with **no-resize** (don't ask, don't resize, don't mention resizing), except for the one-line warning when `--resize=<mode>` was given too. With **`--resize=<mode>`** (and no `--no-resize`), skip the question: map the mode with the table of item 3, then do item 4. Also skip the question if the user already said how the panes should look (for example "open a pane and make them equal": then just do it).

1. **Count the panes in this window**, to describe the best fit:
   - Bash / Git Bash: `tmux list-panes -t "$TMUX_PANE" | wc -l`
   - PowerShell: `(tmux list-panes -t $env:TMUX_PANE).Count`

   Best fit means side by side for 2-3 panes and a grid for 4 or more. This is what `/resize-panes` does when given no mode.

2. **Ask the user** with AskUserQuestion: one question, header `Resize`. The question is "The window now has N panes. Resize them to equal sizes with resize-panes? (you can also type side, stack, grid or fit)". Offer these four options, in this order, and **always keep the cancel option**:
   - `Best fit (fit) (Recommended)`: description says what it will do for N panes, e.g. "side by side for 3 panes" or "grid for 4 panes"
   - `Side by side (side)`: equal widths
   - `Stacked (stack)`: equal heights
   - `No, keep as is`: don't touch the layout

   The grid stays reachable by typing `grid` or `t` in the free-text "Other" answer.

   If AskUserQuestion isn't available, ask in one short line: `Resize the N panes? [fit] best fit / [side] side by side / [stack] stacked / [grid] grid / [no] keep as is`.

3. **Map the answer (or the `--resize=<mode>` value) to a mode.** Matching is case-insensitive, so lowercase and trim the answer first:

   | Answer (option or typed) | Mode | Run |
   |---|---|---|
   | `Best fit`, `fit`, `best`, `auto`, `equal` | best fit | `/resize-panes` with no mode |
   | `Side by side`, `side`, `h`, `horiz` | side by side | `/resize-panes h` |
   | `Stacked`, `stack`, `v`, `vert` | stacked | `/resize-panes v` |
   | `grid`, `t`, `tile`, `tiled` | grid | `/resize-panes t` |
   | `No, keep as is`, `no`, `n`, `cancel`, `keep`, empty, dismissed | cancel | nothing |
   | anything else | cancel | nothing |

4. **Act on it:**
   - **A mode:** run the `resize-panes` skill (Skill tool, skill `resize-panes`, args as in the table: none, `h`, `v` or `t`).

     If that skill isn't installed, apply the layout directly with `tmux select-layout -t "$TMUX_PANE" <layout>` (PowerShell: `$env:TMUX_PANE`):

     | Mode | `<layout>` |
     |---|---|
     | Best fit, 2-3 panes | `even-horizontal` |
     | Best fit, 4+ panes | `tiled` |
     | Side by side | `even-horizontal` |
     | Stacked | `even-vertical` |
     | Grid | `tiled` |

   - **Cancel:** change nothing. Reply in one short line that the layout was left as is, and mention `/resize-panes` for later.

Never resize without the user's answer or a `--resize=<mode>` option.

## Installing the multiplexer

**Always ask the user before installing anything.** Use AskUserQuestion if available, otherwise ask in plain text. Install only after a clear yes.

### Linux

Detect the package manager with `command -v apt-get dnf pacman zypper`.

| System | Command |
|---|---|
| Ubuntu / Debian / WSL | `sudo apt-get update && sudo apt-get install -y tmux` |
| Fedora / RHEL | `sudo dnf install -y tmux` |
| Arch | `sudo pacman -S --noconfirm tmux` |
| openSUSE | `sudo zypper install -y tmux` |

`sudo` usually needs a password, which you can't type. First check with `sudo -n true 2>/dev/null`:

- If it succeeds, run the install command yourself.
- If it fails, give the user the exact command to run in their own terminal, then wait for them to confirm.

### macOS

`brew install tmux` (Homebrew; no sudo needed).

### Installing PowerShell 7 (Windows)

PowerShell 7 is required on Windows. After the user agrees, try the first one that is available:

- `winget install --id Microsoft.PowerShell -e --accept-source-agreements --accept-package-agreements`
- `choco install powershell-core -y`
- Manual: MSI from https://aka.ms/powershell

Then check it with `pwsh -v` (a new terminal may be needed for PATH).

### Windows (psmux)

Details are in `reference/install-psmux-windows.md`.

1. Make sure PowerShell 7 is installed first (see above).
2. Install psmux, trying the first one that is available:
   - `winget install --id marlocarlo.psmux -e --accept-source-agreements --accept-package-agreements`
   - `choco install psmux -y`
   - `scoop bucket add extras; scoop install psmux`
   - `cargo install psmux`
   - Manual: zip from https://github.com/psmux/psmux/releases, then add the folder to PATH.
3. If the install is blocked (company policy, no admin rights), stop and say so. Don't try to work around it.

### After installing (all OSes)

1. Check it with `tmux -V`. On Windows, a new terminal may be needed for PATH to refresh.
2. Explain that **this** Claude session is not inside tmux yet. The new pane can only be split next to it after Claude is restarted inside tmux/psmux (`tmux new -s agents`, then `claude`). Until then, offer the `--detached` / `-Detached` option.

## Notes

- Each extra session uses its own tokens. Don't open panes the user didn't ask for.
- Two sessions editing the same files can overwrite each other. For parallel code changes, suggest a separate git worktree.
- **Pane titles:** the new pane sets its own title in its top border. It turns off title changes from programs for that pane (`allow-set-title off`) and sets `CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1`, so Claude Code doesn't replace the title with the computer name or its own text.
  - If border titles are off, the script turns them on for the running server.
  - To make that permanent, add `set -g pane-border-status top` and `set -g pane-border-format " #{pane_index}: #{pane_title} "` to `~/.tmux.conf` (Linux/macOS) or `~/.psmux.conf` (Windows).
  - To rename an existing pane: `tmux select-pane -t <pane-id> -T "<title>"`. Pane IDs come from `tmux list-panes -a`.
- Resizing rearranges every pane in the window, teammate panes included. That's why Step 5 always asks first. Later, the user can run `/resize-panes` or use `Ctrl-b Space` to cycle layouts.
- To close a session: `/exit` in it, then `exit` in the pane, or `Ctrl-b x`.
