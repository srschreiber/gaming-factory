# Game Factory: see and control whose turn it is on this PC (rules in turn-lib.ps1).
#
#   turn.ps1                               # who is running, who is waiting
#   turn.ps1 -Pause                        # gaming mode: running jobs finish, nothing new starts
#   turn.ps1 -Resume
#   turn.ps1 -Run "cargo test --workspace" [-Dir <folder>] [-Kind build|game] [-Label name] [-Alone "<why>"]
#                                          # run any command in its own turn; exits with the command's exit code
param(
    [switch]$Status,
    [switch]$Pause,
    [switch]$Resume,
    [string]$Run,
    [string]$Dir,
    [ValidateSet("game", "build")][string]$Kind = "build",
    [string]$Label,
    [string]$Alone,   # a game job that needs the PC for itself, and why
    [int]$TurnWaitMins = 120
)
$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "turn-lib.ps1")

if ($Run) {
    if (-not $Label) { $Label = $Run }
    if (-not $Dir) { $Dir = (Get-Location).Path }
    $code = 1
    $turn = Enter-Turn -Kind $Kind -Label $Label -MaxWaitMins $TurnWaitMins -Alone $Alone
    if ($Kind -eq "build") { try { (Get-Process -Id $PID).PriorityClass = "Idle" } catch {} }   # its children too: games go first
    Push-Location $Dir
    try {
        if ($Kind -eq "game" -and -not $turn.nested) { Wait-BuildsIdle 45 }
        cmd /c "$Run 2>&1"
        $code = $LASTEXITCODE
    } finally { Pop-Location; Exit-Turn $turn }
    exit $code
}
if ($Pause) { Use-TurnState { param($st) $st.paused = Get-TurnNow } }
if ($Resume) { Use-TurnState { param($st) $st.paused = [long]0 } }
Use-TurnState {
    param($st)
    $now = Get-TurnNow
    if ($st.paused) { "PAUSED for $([int](($now - $st.paused) / 60)) min (gaming mode): nothing new starts until turn.ps1 -Resume" }
    if (-not $st.holders.Count) { "running: nothing" }
    foreach ($h in $st.holders) { "running: $($h.kind)  $($h.label)  for $($now - $h.since)s  [$($h.id)]$(if ($h.alone) { "  alone: $($h.alone)" })" }
    foreach ($w in $st.waiters) { "waiting: $($w.kind)  $($w.label)  for $($now - $w.since)s$(if ($w.alone) { "  wants to be alone: $($w.alone)" })" }
}
