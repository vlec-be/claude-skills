---
name: resize-panes
description: Resize the tmux (Linux/macOS) or psmux (Windows) panes of the window this Claude Code session runs in so they all get the same size, side by side, stacked or as a grid. Works with the agents session started by Start-ClaudeAgents and panes opened with new-pane. Use when the user asks to equalize, even out, balance, rebalance or resize panes to equal size, or "resize-panes".
argument-hint: "[h|horiz|side|v|vert|stack|t|tile|tiled|fit] [all | --subset=<name>]"
allowed-tools: Bash(tmux select-layout:*), Bash(psmux select-layout:*), Bash(tmux list-panes:*), Bash(psmux list-panes:*), Bash(tmux list-windows:*), Bash(psmux list-windows:*), Bash(tmux display-message:*), Bash(psmux display-message:*), Bash(command -v:*), Bash(echo:*)
---

# resize-panes

Give every pane in **this session's window** the same size. It uses the multiplexer's built-in layouts, so it works the same with tmux and psmux.

Run it only when the user asks. It rearranges every pane in the window, including teammate panes and panes opened with `new-pane`. Pane titles, names and running sessions are not affected.

## Inputs (from `$ARGUMENTS` or the user's request)

Called as `/resize-panes <mode> [all | --subset=<name>]`. The mode is **case-insensitive** (`h` = `H`, `Horiz` = `HORIZ`):

| Mode | tmux layout | Result |
|---|---|---|
| `h`, `horiz`, `side` | `even-horizontal` | Side by side, equal widths |
| `v`, `vert`, `stack` | `even-vertical` | Stacked, equal heights |
| `t`, `tile`, `tiled` | `tiled` | Even grid |
| `fit` or *(none)* | 2-3 panes: `even-horizontal`, 4+ panes: `tiled` | Best fit for the pane count |

- Lowercase the first argument before matching it exactly against the table. If the only argument is `all`, treat it as `fit all`. Anything else: say the valid modes are `h`/`horiz`/`side`, `v`/`vert`/`stack`, `t`/`tile`/`tiled` and `fit`, and stop.
- **scope** (optional second argument, also case-insensitive): `all` = every window of this session (e.g. all windows of the `agents` session). Default: only the window this Claude session is in.
- **subset** (optional): `--subset=<name>` = the window `<name>` of this session instead of this session's window, e.g. a `Tickets` window filled by `new-pane --subset=Tickets` while this Claude runs in the `Chef` window. Letters, digits, `-` and `_` only, no spaces (same rule as `new-pane`): otherwise reply `Subset name "<name>" may only contain letters, digits, '-' and '_'.` and stop. The name is matched exactly (case-sensitive, like tmux). `--subset` alone means `fit --subset=<name>`. Not with `all`: say they can't be combined and stop.

When invoked in plain words instead of the command: "columns", "side by side" means `h`. "Rows", "stacked" means `v`. "Grid" means `t`. "Best fit" or anything unclear means `fit`. Don't ask questions.

## 1. Check that we're inside a multiplexer (do this first)

Both tmux and psmux set `TMUX` and `TMUX_PANE` in every pane. Outside a pane they are not set, so this is a reliable check on every OS.

- Bash / Git Bash: `echo "$TMUX_PANE"`
- PowerShell: `$env:TMUX_PANE`

If it is empty, **do nothing**: don't look for the binary, don't run any tmux/psmux command, don't suggest installing or starting anything. Reply with one short line, `Not running inside tmux/psmux: nothing to resize.`, and stop.

Never run a bare `select-layout` without `-t`. Without a target it would change whichever window the client is looking at, not this one.

## 2. Pick the binary

- Windows (psmux): prefer `psmux`. It also ships `tmux` and `pmux` aliases, so `tmux` works if `psmux` isn't on PATH.
- Linux / macOS: `tmux`.

Bash: `MUX=$(command -v psmux || command -v tmux)`

PowerShell: `$mux = (Get-Command psmux, tmux -ErrorAction SilentlyContinue | Select-Object -First 1).Source`

If neither is found, reply `tmux/psmux not found: nothing to resize.` and stop.

## 3. Pick the target window

Default: this session's window, target `$TMUX_PANE`. With `--subset=<name>`, check the window exists, then use `<session>:<name>` as the target in steps 4 to 6 instead of `$TMUX_PANE`:

```bash
MUX=$(command -v psmux || command -v tmux); S=$("$MUX" display-message -p -t "$TMUX_PANE" '#{session_name}')
"$MUX" list-windows -t "$S" -F '#{window_name}' | grep -qxF -- '<name>' && T="$S:<name>" || echo "NO_SUBSET"
```

```powershell
$s = & $mux display-message -p -t $env:TMUX_PANE '#{session_name}'
if (@(& $mux list-windows -t $s -F '#{window_name}') -contains '<name>') { $t = "${s}:<name>" } else { 'NO_SUBSET' }
```

`NO_SUBSET`: reply `No subset (window) "<name>" in session "<session>". Windows: <list>.` and stop.

## 4. Count the panes (needed for `fit` or no mode)

**Bash:**
```bash
MUX=$(command -v psmux || command -v tmux); "$MUX" list-panes -t "$TMUX_PANE" -F '#{pane_index} #{pane_width}x#{pane_height} #{pane_title}'
```

**PowerShell:**
```powershell
& $mux list-panes -t $env:TMUX_PANE -F '#{pane_index} #{pane_width}x#{pane_height} #{pane_title}'
```

If there is only **1 pane**, say there is nothing to resize and stop.

## 5. Apply the layout

Replace `<layout>` with `even-horizontal`, `even-vertical` or `tiled`.

**This window (default). Bash (Linux, macOS, Git Bash on Windows):**
```bash
MUX=$(command -v psmux || command -v tmux); "$MUX" select-layout -t "$TMUX_PANE" <layout>
```

**PowerShell (Windows):**
```powershell
& $mux select-layout -t $env:TMUX_PANE <layout>
```

**All windows of this session (`all`):** run the layout on each window that has 2 or more panes. With `fit` or no mode, choose the layout per window from its own pane count.

```bash
MUX=$(command -v psmux || command -v tmux)
S=$("$MUX" display-message -p -t "$TMUX_PANE" '#{session_name}')
"$MUX" list-windows -t "$S" -F '#{window_id} #{window_panes}' | while read -r W N; do
  [ "$N" -ge 2 ] && "$MUX" select-layout -t "$W" <layout>
done
```

```powershell
$s = & $mux display-message -p -t $env:TMUX_PANE '#{session_name}'
& $mux list-windows -t $s -F '#{window_id} #{window_panes}' | ForEach-Object {
  $w, $n = $_ -split ' '; if ([int]$n -ge 2) { & $mux select-layout -t $w <layout> }
}
```

If `select-layout -t "$TMUX_PANE"` fails (older psmux builds may only accept a window target), get the window ID with `display-message -p -t "$TMUX_PANE" '#{window_id}'` and retry with `-t <window_id>`.

With `--subset`, replace `-t "$TMUX_PANE"` / `-t $env:TMUX_PANE` by `-t "$T"` / `-t $t` in steps 4 to 6.

## 6. Check and report

Run the `list-panes` command from step 4 again and check that the widths (for `h`) or heights (for `v`) are equal. A difference of **1 cell** is normal: the space taken by the pane borders can't always be split evenly.

Reply in one line, for example: `4 panes in window "Chef" are now an even grid (tiled), about 95x24 each.`

## Notes

- Focus stays on the current pane. Nothing is closed or restarted.
- If panes are too small for the chosen layout (many panes in a narrow terminal), tmux keeps the minimum size it can and some panes may still differ. Suggest `t` (tiled), or moving some sessions to their own window (`new-pane` with `window`).
- `new-pane` doesn't rebalance after splitting, except with `--subset` (it tiles that window). Run `/resize-panes` afterwards when the user wants equal panes, or `/resize-panes <mode> --subset=<name>` for a subset window.
- Manual shortcuts: `Ctrl-b Alt-1` (even-horizontal), `Ctrl-b Alt-2` (even-vertical), `Ctrl-b Alt-5` (tiled), `Ctrl-b Space` (cycle layouts).
