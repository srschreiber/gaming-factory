# Game Factory: host + client on one PC, then compare their logs.
#
#   net-test.ps1 -Exe <path> -Out <dir> -Secs 180 -HostEnv "K=V",... -ClientEnv "K=V",...
#                -Pair "races|net: starting race (\d+)|net: host started race (\d+)" ...
#                -MustSee "client|net: joined as slot" -FailPattern "version mismatch","panicked at"
#
# -Pair "name|hostRegex|clientRegex": the counts of each regex on each side must match (within -Tolerance),
#        and if both regexes capture group 1, the captured value sequences must match too.
# -MustSee "host|regex" or "client|regex": at least one hit required on that side.
# Same safety rules as run-game.ps1: hidden, BelowNormal, only our own two PIDs are stopped. Host and client share one turn.
# A host that would listen on the whole network is refused before the test queues (net.this_pc_only, see run-game.ps1).

param(
    [Parameter(Mandatory)][string]$Exe,
    [Parameter(Mandatory)][string]$Out,
    [int]$Secs = 180,
    [string[]]$HostEnv = @(),
    [string[]]$ClientEnv = @(),
    [string[]]$Pair = @(),
    [string[]]$MustSee = @(),
    [string[]]$FailPattern = @("panicked at", "version mismatch", "game stood still"),
    [int]$MinFramesPer10s = 100,   # 10 fps floor; frozen runs have shown 1-40
    [int]$Tolerance = 1,
    [int]$ClientDelay = 5,
    [string]$WorkDir,
    [int]$TurnWaitMins = 900
)
$ErrorActionPreference = "Stop"
$run = Join-Path $PSScriptRoot "run-game.ps1"
New-Item -ItemType Directory -Force $Out | Out-Null
# Every test gets a port of its own: two multiplayer tests side by side fought over the config's port, and one sat in its lobby
# for 15 minutes. The client's "..._JOIN=127.0.0.1:<port>" names the old one. <Out>\port.txt is for further players, which
# run-game.ps1 sends to the right place by itself.
Remove-Item (Join-Path $Out "port.txt") -Force -ErrorAction SilentlyContinue
if ("$($ClientEnv | Where-Object { $_ -match '_JOIN=127\.0\.0\.1:\d+$' } | Select-Object -First 1)" -match '^(\w+)_JOIN=127\.0\.0\.1:(\d+)$') {
    $portName = $Matches[1] + "_PORT"; $oldPort = $Matches[2]
    $used = @(Get-NetUDPEndpoint -ErrorAction SilentlyContinue | ForEach-Object { $_.LocalPort })
    do { $newPort = Get-Random -Minimum 21000 -Maximum 29000 } while ($newPort -in $used)
    $HostEnv = @($HostEnv | Where-Object { $_ -notlike "$portName=*" }) + "$portName=$newPort"
    $ClientEnv = @($ClientEnv | ForEach-Object { $_ -replace "127\.0\.0\.1:$oldPort$", "127.0.0.1:$newPort" })
    $MustSee = @($MustSee | ForEach-Object { $_ -replace "\b$oldPort\b", "$newPort" })
    Set-Content (Join-Path $Out "port.txt") "$newPort"
}
& $run -Exe $Exe -Out $Out -Tag host -Env $HostEnv -WorkDir $WorkDir -Hosts -CheckOnly | Out-Null
. (Join-Path $PSScriptRoot "turn-lib.ps1")
$turn = Enter-Turn -Kind game -Label ((($Out -split '[\\/]' | Where-Object { $_ } | Select-Object -Last 3) -join '/') + " host+client") -Folder $Out -MaxWaitMins $TurnWaitMins
$busy = 0
try {
if (-not $turn.nested) { Wait-BuildsIdle 45 }
$h = & $run -Exe $Exe -Out $Out -Tag host -Env $HostEnv -WorkDir $WorkDir -Hosts -NoWait | ConvertFrom-Json
Start-Sleep $ClientDelay
$c = & $run -Exe $Exe -Out $Out -Tag client -Env $ClientEnv -WorkDir $WorkDir -NoWait | ConvertFrom-Json
# a script that steps through the test writes "<Out>\done.txt" when it is through: no sitting out the rest of the time
$done = Join-Path $Out "done.txt"; Remove-Item $done -Force -ErrorAction SilentlyContinue; $t0 = Get-Date
$deadline = (Get-Date).AddSeconds($Secs)
$alive = { param($id) $null -ne (Get-Process -Id $id -ErrorAction SilentlyContinue) }
$deaf = { @(Select-String (Join-Path $Out "host.out.txt") -Pattern "host failed|os error 10048" -List -ErrorAction SilentlyContinue).Count -gt 0 }   # no host: nobody can join, end at once
while ((Get-Date) -lt $deadline -and -not (Test-Path $done) -and -not (& $deaf) -and ((& $alive $h.pid) -or (& $alive $c.pid))) { Start-Sleep 2; if (Test-BuildRunning) { $busy += 2 } }
$early = @{ host = -not (& $alive $h.pid); client = -not (& $alive $c.pid) }
if (Test-Path $done) { $Secs = [int]((Get-Date) - $t0).TotalSeconds }
# only the two of this test: Windows gives the number of a game that ended to a newer one
foreach ($id in $h.pid, $c.pid) { Get-Process -Id $id -ErrorAction SilentlyContinue | Where-Object { $_.StartTime -le $t0.AddSeconds(2) } | Stop-Process -Force -ErrorAction SilentlyContinue }
Start-Sleep 1
} finally { Exit-Turn $turn }

$sum = Join-Path $PSScriptRoot "summarise-log.ps1"
$side = @{}
foreach ($t in "host", "client") {
    $side[$t] = & $sum -Logs (Join-Path $Out "$t.out.txt"), (Join-Path $Out "$t.err.txt") -Tag $t -Out $Out -FailPattern $FailPattern -ExitedEarly:$early[$t] -Secs $Secs | ConvertFrom-Json
}
$read = @{ host = @(Get-Content (Join-Path $Out "host.out.txt"), (Join-Path $Out "host.err.txt") -ErrorAction SilentlyContinue)
           client = @(Get-Content (Join-Path $Out "client.out.txt"), (Join-Path $Out "client.err.txt") -ErrorAction SilentlyContinue) }
$checks = @()
foreach ($p in $Pair) {
    $name, $hr, $cr = $p -split '\|', 3
    $hv = @(foreach ($l in $read.host) { if ($l -match $hr) { if ($matches[1]) { $matches[1] } else { "1" } } })
    $cv = @(foreach ($l in $read.client) { if ($l -match $cr) { if ($matches[1]) { $matches[1] } else { "1" } } })
    $n = [math]::Min($hv.Count, $cv.Count)
    $seqOk = ($n -eq 0) -or ((($hv | Select-Object -First $n) -join ',') -eq (($cv | Select-Object -First $n) -join ','))
    $ok = ([math]::Abs($hv.Count - $cv.Count) -le $Tolerance) -and $seqOk
    # 0/0: the run never did this. Not a desync: listed as not exercised, not failed. A run that must do it says so with -MustSee
    $checks += [ordered]@{ check = "pair: $name"; ok = $ok; exercised = ($hv.Count + $cv.Count -gt 0); host = $hv.Count; client = $cv.Count; host_values = ($hv | Select-Object -First 12) -join ','; client_values = ($cv | Select-Object -First 12) -join ',' }
}
foreach ($m in $MustSee) {
    $s, $rx = $m -split '\|', 2
    $hits = @($read[$s] | Where-Object { $_ -match $rx }).Count
    $checks += [ordered]@{ check = "must see on ${s}: $rx"; ok = $hits -gt 0; hits = $hits }
}
foreach ($t in "host", "client") {
    $checks += [ordered]@{ check = "$t has no fail patterns"; ok = $side[$t].fail_hits -eq 0; hits = $side[$t].fail_hits; samples = $side[$t].fail_samples }
    $checks += [ordered]@{ check = "$t ran the whole time"; ok = -not $early[$t] }
    # a frozen or starved side still prints its start lines; require the engine frame counter to keep moving
    $f = $side[$t].frames_per_10s_min
    $checks += [ordered]@{ check = "$t kept running (frames per 10 s >= $MinFramesPer10s)"; ok = ($null -ne $f) -and ($f -ge $MinFramesPer10s); frames_per_10s_min = $f }
}
$res = [ordered]@{ pass = -not ($checks | Where-Object { -not $_.ok }); checks = $checks; host = $side.host; client = $side.client }
$res.build_beside_s = $busy   # above 0: a build ran beside the games, timings are unreliable
$json = $res | ConvertTo-Json -Depth 5
Set-Content (Join-Path $Out "net.summary.json") $json -Encoding utf8
$json
