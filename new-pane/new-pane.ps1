<#
.SYNOPSIS
    Opens a new Claude Code session in a new psmux/tmux pane (or window), in a given directory.
    Windows (psmux). Used by the "new-pane" Claude Code skill; can also be run by hand.
    Requires PowerShell 7 (pwsh) for the new pane; the script itself also runs under Windows
    PowerShell 5.1 so it can report a missing pwsh.

    -Subset <name> opens the pane in the window <name> of this psmux session (created when missing),
    then tiles that window's panes. Layout is ignored with -Subset.

    Exit codes: 0 OK | 1 error | 2 psmux/tmux missing | 3 not running inside psmux/tmux | 4 PowerShell 7 missing

.EXAMPLE
    pwsh -File new-pane.ps1 -Dir C:\dev\my-project -Name PROJ-123 -Prompt "Read ticket PROJ-123 and propose a plan"

.EXAMPLE
    pwsh -File new-pane.ps1 -Dir C:\dev\my-project -Name PROJ-123 -Subset Tickets
#>
param(
    [string]$Dir = (Get-Location).Path,
    [string]$Name,
    [string]$Title,
    [ValidateSet('h', 'v', 'window')]
    [string]$Layout = 'h',
    [string]$Prompt,
    [string]$PromptFile,
    [string]$Subset,
    [switch]$Focus,
    [switch]$Detached
)

$ErrorActionPreference = 'Stop'
$SideSession = 'claude-side'

# --- Checks ---------------------------------------------------------------
# PowerShell 7 (pwsh) is required: it runs the Claude session inside the new pane.
# (This script itself stays 5.1-compatible so it can report the missing pwsh.)
if (-not (Get-Command pwsh -ErrorAction SilentlyContinue)) {
    Write-Output 'MISSING_PWSH: PowerShell 7 (pwsh) is not installed. Install with: winget install --id Microsoft.PowerShell -e   (or: choco install powershell-core / https://aka.ms/powershell), then open a new terminal.'
    exit 4
}
if (-not (Get-Command tmux -ErrorAction SilentlyContinue)) {
    Write-Output 'MISSING_MULTIPLEXER: psmux (tmux for Windows) is not installed. Install with: winget install --id marlocarlo.psmux -e   (or: choco install psmux / scoop install psmux / cargo install psmux), then open a new terminal.'
    exit 2
}
if (-not (Get-Command claude -ErrorAction SilentlyContinue)) {
    Write-Output "ERROR: 'claude' not found on PATH."
    exit 1
}
if (-not (Test-Path -LiteralPath $Dir -PathType Container)) {
    Write-Output "ERROR: directory not found: $Dir"
    exit 1
}
$Dir = (Resolve-Path -LiteralPath $Dir).Path

if ($Name -and $Name -notmatch '^[A-Za-z0-9_-]+$') {
    Write-Output "ERROR: name '$Name' may only contain letters, digits, '-' and '_'."
    exit 1
}
if ($Subset -and $Subset -notmatch '^[A-Za-z0-9_-]+$') {
    Write-Output "ERROR: subset '$Subset' may only contain letters, digits, '-' and '_'."
    exit 1
}
if ($Subset -and $Detached) {
    Write-Output 'ERROR: -Subset and -Detached cannot be combined.'
    exit 1
}
if ($PromptFile) {
    if (-not (Test-Path -LiteralPath $PromptFile -PathType Leaf)) { Write-Output "ERROR: prompt file not found: $PromptFile"; exit 1 }
    $Prompt = Get-Content -LiteralPath $PromptFile -Raw
}
if (-not $env:TMUX -and -not $Detached) {
    Write-Output "NOT_IN_TMUX: this Claude session is not running inside psmux/tmux, so there is no pane to split. Re-run with -Detached to open it in the background session '$SideSession', or restart Claude inside psmux (e.g. Start-ClaudeAgents.cmd)."
    exit 3
}

# Shell used inside the new pane (checked above).
$shellExe = 'pwsh'

# --- Launcher run inside the new pane --------------------------------------
# A small script avoids quoting problems with psmux command lines.
$id       = if ($Name) { $Name } else { Get-Date -Format 'HHmmss' }
$launcher = Join-Path $env:TEMP "claude-pane-$id-$PID.ps1"
$safeDir  = $Dir -replace "'", "''"
$banner   = ("Claude session$(if ($Name) { " $Name" }) starting in: $Dir") -replace "'", "''"

# Pane title shown in the pane border: -Title, else the name, else "Claude - <folder>".
if (-not $Title) { $Title = if ($Name) { $Name } else { "Claude - $(Split-Path -Leaf $Dir)" } }
$safeTitle = $Title -replace "'", "''"

$lines = @(
    "Set-Location -LiteralPath '$safeDir'"
    "[System.Environment]::CurrentDirectory = '$safeDir'"
    "`$env:CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS = '1'"
    # Keep the pane title fixed: stop Claude Code from changing the terminal title, then set ours.
    "`$env:CLAUDE_CODE_DISABLE_TERMINAL_TITLE = '1'"
    "if (`$env:TMUX_PANE) { tmux set-option -p -t `$env:TMUX_PANE allow-set-title off 2>`$null; tmux select-pane -t `$env:TMUX_PANE -T '$safeTitle' 2>`$null }"
    "Write-Host '$banner' -ForegroundColor Green"
)
$claudeArgs = @("'--teammate-mode'", "'tmux'")
if ($Name) { $claudeArgs += @("'--name'", "'$Name'") }
if ($Prompt) {
    # Store the prompt in a file and read it back: no escaping issues with quotes or new lines.
    $promptPath = Join-Path $env:TEMP "claude-pane-$id-$PID.prompt.txt"
    Set-Content -LiteralPath $promptPath -Value $Prompt -Encoding UTF8 -NoNewline
    $lines += "`$firstPrompt = Get-Content -LiteralPath '$($promptPath -replace "'", "''")' -Raw"
    $claudeArgs += '$firstPrompt'
}
$lines += "claude $($claudeArgs -join ' ')"
Set-Content -LiteralPath $launcher -Value ($lines -join "`r`n") -Encoding UTF8

$paneCmd = @($shellExe, '-NoLogo', '-NoExit', '-ExecutionPolicy', 'Bypass', '-File', $launcher)

# Show pane titles in the pane borders, if not already on (affects the running psmux server only;
# add "set -g pane-border-status top" to ~/.psmux.conf to make it permanent).
$borderStatus = (& tmux show-options -gv pane-border-status 2>$null | Out-String).Trim()
if (-not $borderStatus -or $borderStatus -eq 'off') {
    & tmux set-option -g pane-border-status top 2>$null | Out-Null
    & tmux set-option -g pane-border-format ' #{pane_index}: #{pane_title} ' 2>$null | Out-Null
}

# --- Detached: open in a background psmux session ---------------------------
if ($Detached) {
    $winName = if ($Name) { $Name } else { 'claude' }
    & tmux has-session -t $SideSession 2>$null
    if ($LASTEXITCODE -eq 0) {
        & tmux @(@('new-window', '-d', '-t', "${SideSession}:", '-n', $winName, '-c', $Dir) + $paneCmd)
    } else {
        & tmux @(@('new-session', '-d', '-s', $SideSession, '-n', $winName, '-c', $Dir) + $paneCmd)
    }
    if ($LASTEXITCODE -ne 0) { Write-Output "ERROR: psmux returned exit code $LASTEXITCODE."; exit 1 }
    Write-Output "OK: opened Claude Code$(if ($Name) { " '$Name'" }) in $Dir, in the background session '$SideSession' (window '$winName'). Attach with: tmux attach -t $SideSession"
    exit 0
}

# --- Open the pane / window -------------------------------------------------
# -Subset: a named window of this session; split it when it exists, else create it.
$subsetExists = $false
if ($Subset) {
    $session = (& tmux display-message -p -t $env:TMUX_PANE '#{session_name}' 2>$null | Out-String).Trim()
    $subsetExists = @(& tmux list-windows -t $session -F '#{window_name}' 2>$null) -contains $Subset
    $tmuxArgs = if ($subsetExists) { @('split-window', '-t', "${session}:$Subset") } else { @('new-window', '-t', "${session}:", '-n', $Subset) }
} else {
    $tmuxArgs = switch ($Layout) {
        'window' { @('new-window') + ($(if ($Name) { @('-n', $Name) } else { @() })) }
        'v'      { @('split-window', '-v') }
        default  { @('split-window', '-h') }
    }
    if ($Layout -ne 'window' -and $env:TMUX_PANE) { $tmuxArgs += @('-t', $env:TMUX_PANE) }  # split *this* session's pane
}
if (-not $Focus) { $tmuxArgs += '-d' }                                                 # keep focus on the main session
$tmuxArgs += @('-c', $Dir)
$tmuxArgs += $paneCmd

& tmux @tmuxArgs
if ($LASTEXITCODE -ne 0) {
    Write-Output "ERROR: psmux returned exit code $LASTEXITCODE. Command: tmux $($tmuxArgs -join ' ')"
    exit 1
}

if ($subsetExists) { & tmux select-layout -t "${session}:$Subset" tiled 2>$null | Out-Null }

$where = if ($Subset) { if ($subsetExists) { "new pane in subset '$Subset' (tiled)" } else { "new subset (window) '$Subset'" } } elseif ($Layout -eq 'window') { 'new window' } else { "new pane ($Layout split)" }
Write-Output "OK: opened a $where$(if ($Name) { " named '$Name'" }) titled '$Title', running Claude Code in $Dir"
