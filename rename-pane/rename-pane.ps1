<#
.SYNOPSIS
    Renames the psmux/tmux pane this Claude Code session runs in (sub-panes only: the main
    "Chef" session is refused). With -Sync it also renames the Claude Code session itself, by
    typing "/rename <name>" into this pane a few seconds later (after the turn ends).
    Windows (psmux). Used by the "rename-pane" Claude Code skill. Runs in PowerShell 7 or 5.1.

    Exit codes: 0 OK | 1 error | 2 psmux/tmux missing | 3 not inside psmux/tmux | 5 main (Chef) pane refused

    Main-pane detection (any match = Chef). Override the names with $env:CLAUDE_CHEF_TITLE /
    $env:CLAUDE_CHEF_WINDOW if you changed them in Start-ClaudeAgents:
      1. pane option @claude-role = chef (if set),
      2. pane title starts with "Chef's Main session",
      3. window is "Chef" (or "Chef-<n>", from a second session such as agents-2) and this is
         the oldest pane of that window.

.EXAMPLE
    pwsh -NoProfile -File rename-pane.ps1 -Name "PROJ-123 review" -Sync
    pwsh -NoProfile -File rename-pane.ps1 -Check
#>
param(
    [string]$Name,
    [switch]$Sync,
    [int]$Delay = 3,
    [switch]$Check
)

$ErrorActionPreference = 'Continue'
$ChefTitle  = if ($env:CLAUDE_CHEF_TITLE)  { $env:CLAUDE_CHEF_TITLE }  else { "Chef's Main session" }
$ChefWindow = if ($env:CLAUDE_CHEF_WINDOW) { $env:CLAUDE_CHEF_WINDOW } else { 'Chef' }

# 1. Inside psmux/tmux? Both set TMUX and TMUX_PANE in every pane. If not: do nothing.
if (-not $env:TMUX -or -not $env:TMUX_PANE) {
    Write-Output 'NOT_IN_TMUX: this Claude session is not running inside psmux/tmux. Nothing renamed.'
    exit 3
}
$pane = $env:TMUX_PANE

# 2. Binary: psmux (also ships tmux/pmux aliases) or tmux.
$mux = (Get-Command psmux, tmux, pmux -ErrorAction SilentlyContinue | Select-Object -First 1).Source
if (-not $mux) {
    Write-Output 'MISSING_MULTIPLEXER: psmux/tmux not found on PATH. Nothing renamed.'
    exit 2
}
function Mux { & $mux @args 2>$null }
# Chef window of any main session: Chef, Chef-2, Chef-3...
$chefWindowRe = '^' + [regex]::Escape($ChefWindow) + '(-\d+)?$'

# 3. Is this the main (Chef) pane?
$info = (Mux display-message -p -t $pane '#{session_name}|#{window_name}|#{window_panes}|#{pane_id}|#{pane_title}' | Out-String).Trim()
if (-not $info) { Write-Output "ERROR: could not read pane $pane from $mux."; exit 1 }
$session, $window, $nPanes, $paneId, $title = $info -split '\|', 5

$role  = (Mux show-options -pqv -t $pane '@claude-role' | Out-String).Trim()
# Oldest pane of this window (pane IDs only grow): in the Chef window, that is the main session.
$first = Mux list-panes -t $pane -F '#{pane_id}' |
         ForEach-Object { $_.Trim().TrimStart('%') } | Where-Object { $_ -match '^\d+$' } |
         ForEach-Object { [int]$_ } | Sort-Object | Select-Object -First 1

$isChef = $false; $why = ''
if ($role -eq 'chef')                                { $isChef = $true; $why = 'pane option @claude-role=chef' }
elseif ($title.StartsWith($ChefTitle))               { $isChef = $true; $why = "pane title '$title'" }
elseif ($window -match $chefWindowRe -and $null -ne $first -and $paneId.TrimStart('%') -eq "$first") {
                                                       $isChef = $true; $why = "first pane of window '$window'" }

if ($Check) {
    if ($isChef) { Write-Output "CHEF: $paneId in session '$session', window '$window' ($why)"; exit 5 }
    Write-Output "SUB: $paneId in session '$session', window '$window', title '$title'"; exit 0
}
if ($isChef) {
    Write-Output "CHEF_REFUSED: this is the main session ($why). Renaming it is not allowed. Nothing renamed."
    exit 5
}

# 4. Validate the name.
$Name = "$Name".Trim()
if (-not $Name)          { Write-Output 'ERROR: no name given (-Name).'; exit 1 }
if ($Name.Length -gt 50) { Write-Output 'ERROR: name is longer than 50 characters.'; exit 1 }
if ($Name -notmatch '^[A-Za-z0-9 ._:/()+@-]+$') {
    Write-Output "ERROR: name '$Name' may only contain letters, digits, spaces and . _ - : / ( ) + @"
    exit 1
}
# Names beginning with "Chef" (any casing) belong to the main session: see rename-chef-pane.
if ($Name -match '^chef' -or $Name.StartsWith($ChefTitle) -or $Name -match $chefWindowRe) {
    Write-Output "ERROR: '$Name' begins with 'Chef', reserved for the main session (rename it with rename-chef-pane)."
    exit 1
}

# 5. Rename the pane. Stop programs (Claude Code) from overwriting the title, then set it.
Mux set-option -p -t $pane allow-set-title off | Out-Null
Mux set-option -p -t $pane '@title' $Name | Out-Null
& $mux select-pane -t $pane -T $Name 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) { Write-Output "ERROR: $mux select-pane -T failed."; exit 1 }

# Show pane titles in the borders if they are off (running server only).
$bs = (Mux show-options -gv pane-border-status | Out-String).Trim()
if (-not $bs -or $bs -eq 'off') {
    Mux set-option -g pane-border-status top | Out-Null
    Mux set-option -g pane-border-format ' #{pane_index}: #{pane_title} ' | Out-Null
}

# A pane alone in its own window (new-pane "window" layout): rename the window too.
$winMsg = ''
if ($nPanes -eq '1' -and $window -notmatch $chefWindowRe) {
    & $mux rename-window -t $pane $Name 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) {
        Mux set-option -w -t $pane automatic-rename off | Out-Null
        $winMsg = ' (window renamed too)'
    }
}

$now = (Mux display-message -p -t $pane '#{pane_title}' | Out-String).Trim()
if ($now -ne $Name) { Write-Output "ERROR: pane title is '$now' after renaming, expected '$Name'."; exit 1 }

# 6. -Sync: rename the Claude Code session too, by typing "/rename <name>" into this pane
#    once the current turn has ended. Runs hidden and detached so this script returns at once.
$syncMsg = ''
if ($Sync) {
    if ($Delay -lt 1) { $Delay = 3 }
    $q   = { param($s) "'" + ($s -replace "'", "''") + "'" }
    $job = Join-Path $env:TEMP "rename-pane-sync-$PID.ps1"
    @(
        "Start-Sleep -Seconds $Delay"
        "& $(& $q $mux) send-keys -t $(& $q $pane) $(& $q "/rename $Name")"
        'Start-Sleep -Seconds 1'
        "& $(& $q $mux) send-keys -t $(& $q $pane) Enter"
        "Remove-Item -LiteralPath $(& $q $job) -ErrorAction SilentlyContinue"
    ) -join "`r`n" | Set-Content -LiteralPath $job -Encoding UTF8
    $shell = if (Get-Command pwsh -ErrorAction SilentlyContinue) { 'pwsh' } else { 'powershell' }
    Start-Process -WindowStyle Hidden -FilePath $shell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$job`"")
    $syncMsg = "; Claude session will be renamed with '/rename $Name' in ${Delay}s"
}

Write-Output "OK: pane $paneId renamed to '$Name'$winMsg$syncMsg"
exit 0
