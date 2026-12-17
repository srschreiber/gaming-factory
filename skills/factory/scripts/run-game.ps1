# Game Factory: launch ONE automated game run safely and summarise its log.
#
#   run-game.ps1 -Exe <path> -Out <dir> -Secs 120 [-Env "K=V","K2=V2"] [-WorkDir <dir>] [-Tag smoke]
#                [-FailPattern "panicked","ERROR"] [-ShowWindow]
#
# Safety rules (the user records their screen and may be playing the game):
#   * the window is hidden (-WindowStyle Hidden) unless -ShowWindow; the game's own env vars should also hide/mute it
#   * the process runs at BelowNormal priority
#   * only the process THIS script started is ever stopped (by PID); never Stop-Process -Name
# Writes <Out>\<Tag>.out.txt, <Tag>.err.txt and <Tag>.summary.json, and prints the summary JSON.

param(
    [Parameter(Mandatory)][string]$Exe,
    [Parameter(Mandatory)][string]$Out,
    [int]$Secs = 120,
    [string[]]$Env = @(),
    [string]$WorkDir,
    [string]$Tag = "run",
    [string[]]$FailPattern = @("panicked at", "thread '.*' panicked", "\bFATAL\b"),
    [switch]$ShowWindow,
    [switch]$NoWait
)

$ErrorActionPreference = "Stop"
New-Item -ItemType Directory -Force $Out | Out-Null
if (-not (Test-Path $Exe)) { throw "exe not found: $Exe" }
if (-not $WorkDir) { $WorkDir = Split-Path $Exe }

# env for the child only: set, start, restore
$saved = @{}
foreach ($kv in $Env) {
    $k, $v = $kv -split '=', 2
    # output folders handed to the game (e.g. a screenshot dir inside -Out) must exist first
    if ($v -and $v.Replace('\', '/').StartsWith($Out.Replace('\', '/')) -and -not [IO.Path]::GetExtension($v)) { New-Item -ItemType Directory -Force $v | Out-Null }
    $saved[$k] = [Environment]::GetEnvironmentVariable($k, "Process")
    [Environment]::SetEnvironmentVariable($k, $v, "Process")
}
$stdout = Join-Path $Out "$Tag.out.txt"
$stderr = Join-Path $Out "$Tag.err.txt"
$style = if ($ShowWindow) { "Normal" } else { "Hidden" }
try {
    $p = Start-Process -FilePath $Exe -WorkingDirectory $WorkDir -WindowStyle $style -PassThru `
        -RedirectStandardOutput $stdout -RedirectStandardError $stderr
} finally {
    foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k], "Process") }
}
try { $p.PriorityClass = "BelowNormal" } catch {}
Set-Content (Join-Path $Out "$Tag.pid") $p.Id
if ($NoWait) { "{""pid"": $($p.Id)}"; return }

$exited = $p.WaitForExit($Secs * 1000)
if (-not $exited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue; Start-Sleep 1 }

& (Join-Path $PSScriptRoot "summarise-log.ps1") -Logs $stdout, $stderr -Tag $Tag -Out $Out -FailPattern $FailPattern `
    -ExitedEarly:$exited -ExitCode $(if ($exited) { $p.ExitCode } else { -1 }) -Secs $Secs
