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
#   * a test stays on this PC: the config's net.this_pc_only names the game's switch for it. Every run gets it, and a host whose
#     exe doesn't know it is refused before anything starts (-Hosts: this run is one; -CheckOnly: only check, print the env)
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
    [switch]$Hosts,            # others join this run (net-test.ps1 says so); the config's "hosts" finds it by env or exe too
    [switch]$CheckOnly,        # only the check whether this run may host; takes no turn, starts nothing
    [string]$Alone,            # why this run needs the PC for itself
    [int]$TurnWaitMins = 900,  # give up if it isn't our turn by then (gaming mode doesn't count)
    [int]$IdleWaitMins = 45,   # then wait for builds started outside the factory scripts; 0 = don't wait
    [switch]$AllowBusy         # run even if such a build is still going (numbers will be unreliable)
)

$ErrorActionPreference = "Stop"
New-Item -ItemType Directory -Force $Out | Out-Null
if (-not (Test-Path $Exe)) { throw "exe not found: $Exe" }
if (-not $WorkDir) { $WorkDir = Split-Path $Exe }

# Test runs stay on this PC. Hosts on the whole network went unnoticed for days, because each script had to think of the switch
# itself. The first config with net.this_pc_only counts, upwards from -WorkDir, -Exe and -Out: old worktrees don't have it yet,
# so <evidence_root>/<project>/.factory/config.json can hold it for them. No such entry: nothing changes.
$local = $null
foreach ($from in @($WorkDir, $Exe, $Out | Where-Object { $_ -and (Test-Path -LiteralPath $_) })) {
    for ($d = (Resolve-Path -LiteralPath $from).ProviderPath; $d -and -not $local; $d = Split-Path $d) {
        $f = Join-Path $d ".factory\config.json"
        if (Test-Path -LiteralPath $f) { try { $local = (Get-Content -LiteralPath $f -Raw | ConvertFrom-Json).net.this_pc_only } catch {} }
    }
}
if ($local) {
    $names = @($local.env | ForEach-Object { ($_ -split '=', 2)[0] })
    $Env = @($Env | Where-Object { ($_ -split '=', 2)[0] -notin $names }) + @($local.env)
    $isHost = $Hosts -or ($local.hosts -and @(@($Env) + $Exe | Where-Object { $_ -match $local.hosts }).Count -gt 0)
    # a switch that older exes know and that keeps them here too; the last one given counts, as it does for the game
    $kept = @($local.or_env | Where-Object { $_ } | Where-Object {
        $k, $want = $_ -split '=', 2
        $has = @($Env | Where-Object { ($_ -split '=', 2)[0] -eq $k } | ForEach-Object { ($_ -split '=', 2)[1] })
        $(if ($has.Count) { $has[-1] } else { [Environment]::GetEnvironmentVariable($k, "Process") }) -eq $want
    }).Count -gt 0
    if ($isHost -and -not $kept) {
        # does this exe know the switch? Its log line about it stands in the exe as plain text (read in pieces: exes are big)
        $knows = $false; $latin = [Text.Encoding]::GetEncoding(28591); $buf = New-Object byte[] 4MB; $rest = ""
        $in = [IO.File]::Open((Resolve-Path -LiteralPath $Exe).ProviderPath, "Open", "Read", "ReadWrite, Delete")
        try {
            while (-not $knows -and ($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
                $text = $rest + $latin.GetString($buf, 0, $n)
                $knows = $text.IndexOf([string]$local.knows, [StringComparison]::Ordinal) -ge 0
                $rest = $text.Substring([math]::Max(0, $text.Length - $local.knows.Length))
            }
        } finally { $in.Close() }
        if (-not $knows) { throw "REFUSED: $Exe would host on the whole network. It is older than $($local.env -join ', ') ('$($local.knows)' is not in it). Use a newer exe or host with $($local.or_env -join ' or ')" }
    }
}
if ($CheckOnly) { $Env; return }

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
