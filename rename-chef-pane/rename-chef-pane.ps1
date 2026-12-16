<#
.SYNOPSIS
    Renames the main "Chef" psmux/tmux pane this Claude Code session runs in. With -SyncWindow
    it also renames the window, if config.json allows it (allow_window_sync).
    Windows (psmux). Used by the "rename-chef-pane" Claude Code skill. Runs in PowerShell 7 or 5.1.

    Refused unless this session runs inside psmux/tmux and the pane title already contains "Chef".
    The new name always begins with "Chef": "Energy" becomes "Chef Energy", "chef energy" "Chef energy".

    A name already used by another pane or window (any session, case ignored) is refused with
    exit code 7, unless -Force.

    Exit codes: 0 OK | 1 error / invalid name | 2 psmux/tmux missing | 3 not inside psmux/tmux
                | 6 not a Chef pane (title without "Chef") | 7 name already in use

.EXAMPLE
    pwsh -NoProfile -File rename-chef-pane.ps1 -Name "Chef Energy" -SyncWindow
#>
param(
    [string]$Name,
    [switch]$SyncWindow,
    [switch]$Force
)

$ErrorActionPreference = 'Continue'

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

# 3. The current name must already contain "Chef".
$info = (Mux display-message -p -t $pane '#{session_name}|#{window_id}|#{pane_id}|#{window_name}|#{pane_title}' | Out-String).Trim()
if (-not $info) { Write-Output "ERROR: could not read pane $pane from $mux."; exit 1 }
$session, $windowId, $paneId, $window, $title = $info -split '\|', 5
if (-not $title.Contains('Chef')) {
    Write-Output "NOT_CHEF: pane title '$title' does not contain 'Chef'. Nothing renamed."
    exit 6
}

# 4. New name: always begins with "Chef" (added when missing), 50 characters max, safe characters.
$Name = "$Name".Trim()
if (-not $Name) { Write-Output 'ERROR: no name given (-Name).'; exit 1 }
if ($Name -match '^chef') { $Name = 'Chef' + $Name.Substring(4) } else { $Name = "Chef $Name" }
if ($Name.Length -gt 50)           { Write-Output 'ERROR: name is longer than 50 characters.'; exit 1 }
if ($Name -notmatch "^[A-Za-z0-9 ._:/()+@'-]+$") {
    Write-Output "ERROR: name '$Name' may only contain letters, digits, spaces and . _ - : / ( ) + @ '"
    exit 1
}

# 5. Name already used by another pane or window, in any session? (psmux pane/window ids are
#    per session: compare them with the session name.) Refused unless -Force.
if (-not $Force) {
    $used = @(Mux list-panes -a -F '#{session_name}|#{pane_id}|#{pane_title}' | ForEach-Object {
        $s, $id, $t = "$_" -split '\|', 3
        if ($t -ieq $Name -and -not ($s -eq $session -and $id -eq $paneId)) { "pane $id in session '$s'" } })
    $used += @(Mux list-windows -a -F '#{session_name}|#{window_id}|#{window_name}' | ForEach-Object {
        $s, $id, $w = "$_" -split '\|', 3
        if ($w -ieq $Name -and -not ($s -eq $session -and $id -eq $windowId)) { "window '$w' in session '$s'" } })
    if ($used.Count -gt 0) {
        Write-Output "NAME_IN_USE: '$Name' is already used by $($used -join ', '). Nothing renamed."
        exit 7
    }
}

# 6. Rename the pane. Keep the Chef role, so the sub-pane skills still refuse this pane.
Mux set-option -p -t $pane '@claude-role' chef | Out-Null
Mux set-option -p -t $pane allow-set-title off | Out-Null
Mux set-option -p -t $pane '@title' $Name | Out-Null
& $mux select-pane -t $pane -T $Name 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) { Write-Output "ERROR: $mux select-pane -T failed."; exit 1 }
$now = (Mux display-message -p -t $pane '#{pane_title}' | Out-String).Trim()
if ($now -ne $Name) { Write-Output "ERROR: pane title is '$now' after renaming, expected '$Name'."; exit 1 }

# 7. -SyncWindow: rename the window too, if config.json allows it.
$winMsg = ''
if ($SyncWindow) {
    $allowed = $false
    $config = Join-Path $PSScriptRoot 'config.json'
    if (Test-Path -LiteralPath $config) {
        try { $allowed = [bool](Get-Content -LiteralPath $config -Raw | ConvertFrom-Json).allow_window_sync } catch {}
    }
    if (-not $allowed) {
        $winMsg = "; window not renamed: allow_window_sync is off in $config"
    } else {
        & $mux rename-window -t $pane $Name 2>$null | Out-Null
        if ($LASTEXITCODE -ne 0) { Write-Output "ERROR: pane renamed, but $mux rename-window failed."; exit 1 }
        Mux set-option -w -t $pane automatic-rename off | Out-Null
        # Terminal tab title: follow the new name when the start script turned set-titles on.
        if ((Mux show-options -t $pane -v set-titles | Out-String).Trim() -eq 'on') {
            Mux set-option -t $pane set-titles-string ($Name -replace '#', '##') | Out-Null
        }
        $winMsg = " (window '$window' renamed too)"
    }
}

Write-Output "OK: Chef pane $paneId renamed from '$title' to '$Name'$winMsg"
exit 0
