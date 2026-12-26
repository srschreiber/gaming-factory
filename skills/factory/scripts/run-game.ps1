# Game Factory: launch ONE automated game run safely and summarise its log.
#
#   run-game.ps1 -Exe <path> -Out <dir> -Secs 120 [-Env "K=V","K2=V2"] [-WorkDir <dir>] [-Tag smoke]
#                [-FailPattern "panicked","ERROR"] [-ShowWindow] [-NoWait]
#
# Waits for its turn first (turn-lib.ps1): up to 2 game jobs share this PC, never beside a build. -Alone "<why>" asks for the
# PC alone (speed tests get that by themselves). "shared_with" in <Tag>.turn.json names the jobs beside it. With -NoWait the game
# keeps the turn until it quits; a second -NoWait game with the same -Out (host + guest) joins it.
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
    [string[]]$FailPattern = @("panicked at", "thread '.*' panicked", "\bFATAL\b", "game stood still"),
    [switch]$ShowWindow,
    [switch]$NoWait,
    [string]$Alone,            # why this run needs the PC for itself
    [int]$TurnWaitMins = 120,  # give up if it isn't our turn by then (gaming mode doesn't count)
    [int]$IdleWaitMins = 45,   # then wait for builds started outside the factory scripts; 0 = don't wait
    [switch]$AllowBusy         # run even if such a build is still going (numbers will be unreliable)
)

$ErrorActionPreference = "Stop"
New-Item -ItemType Directory -Force $Out | Out-Null
if (-not (Test-Path $Exe)) { throw "exe not found: $Exe" }
if (-not $WorkDir) { $WorkDir = Split-Path $Exe }

. (Join-Path $PSScriptRoot "turn-lib.ps1")
$label = (($Out -split '[\\/]' | Where-Object { $_ } | Select-Object -Last 3) -join '/') + " $Tag"
$group = if ($NoWait) { [IO.Path]::GetFullPath($Out) } else { "" }
$turn = Enter-Turn -Kind game -Label $label -Group $group -Folder $Out -MaxWaitMins $TurnWaitMins -Alone $Alone
$toGames = $false
try {
if (-not $turn.nested) { Wait-BuildsIdle $IdleWaitMins -AllowBusy:$AllowBusy }
# one more player of a running net-test (its folder lies inside that test's folder): to the port that test got
$portFile = Join-Path (Split-Path ([IO.Path]::GetFullPath($Out))) "port.txt"
if (Test-Path $portFile) { $testPort = (Get-Content $portFile -Raw).Trim(); $Env = @($Env | ForEach-Object { $_ -replace '(_JOIN=127\.0\.0\.1:)\d+$', "`${1}$testPort" }) }

# Hidden windows run on DX12, and there wgpu takes the old FXC shader compiler unless it finds dxcompiler.dll: the same game had
# everything ready after 78 s with FXC and after 12 s with DXC. So lend it the one of the installed Windows SDK. FACTORY_DXC=0: don't.
$given = @($Env | ForEach-Object { ($_ -split '=', 2)[0] })
if ($env:FACTORY_DXC -ne "0" -and -not $env:WGPU_DX12_COMPILER -and $given -notcontains "WGPU_DX12_COMPILER" -and $given -notcontains "PATH") {
    $dxc = Get-ChildItem (Join-Path ${env:ProgramFiles(x86)} "Windows Kits\10\bin\*\x64\dxcompiler.dll") -ErrorAction SilentlyContinue | Sort-Object { try { [version]$_.Directory.Parent.Name } catch { [version]"0.0" } } | Select-Object -Last 1
    # older ones are refused by wgpu (it wants 1.8.2502)
    if ($dxc -and [version]$dxc.Directory.Parent.Name -ge [version]"10.0.26100.0") { $Env = @($Env) + "WGPU_DX12_COMPILER=dxc" + "PATH=$($dxc.DirectoryName);$env:PATH" }
}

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
Add-TurnGame $turn $p.Id $(if ($NoWait) { [math]::Max($Secs, 3600) } else { $Secs })
if ($NoWait) {
    # nobody waits for it, so somebody has to end it if it is forgotten
    $limit = if ($PSBoundParameters.ContainsKey("Secs")) { $Secs + 600 } else { 3600 }
    $reap = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $PSScriptRoot "reap-game.ps1")`" -GameId $($p.Id) -Ticks $($p.StartTime.ToUniversalTime().Ticks) -Secs $limit -HostPid `"$(Join-Path (Split-Path $Out) "host.pid")`" -Log `"$(Join-Path $Out "$Tag.reaped.txt")`""
    Start-Process (Get-Process -Id $PID).Path $reap -WindowStyle Hidden | Out-Null
}
if ($NoWait) { $toGames = $true; "{""pid"": $($p.Id), ""turn"": ""$($turn.id)""}"; return }

# count seconds with a build going on beside the game, so judges know when the numbers are unreliable
$busy = 0
$clock = [Diagnostics.Stopwatch]::StartNew()
while (-not ($exited = $p.WaitForExit([int][math]::Max(0, [math]::Min(2000, $Secs * 1000 - $clock.ElapsedMilliseconds)))) -and $clock.ElapsedMilliseconds -lt $Secs * 1000) {
    if (Test-BuildRunning) { $busy += 2 }
}
if (-not $exited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue; Start-Sleep 1 }
} finally {
    $with = Get-TurnShared $turn
    Exit-Turn $turn -ToGames:$toGames
}
Set-Content (Join-Path $Out "$Tag.turn.json") (@{ waited_s = $turn.waited_s; build_beside_s = $busy; shared_with = @($with) } | ConvertTo-Json -Compress)

& (Join-Path $PSScriptRoot "summarise-log.ps1") -Logs $stdout, $stderr -Tag $Tag -Out $Out -FailPattern $FailPattern `
    -ExitedEarly:$exited -ExitCode $(if ($exited) { $p.ExitCode } else { -1 }) -Secs $Secs
