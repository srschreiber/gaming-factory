# Game Factory: take turns on this PC. Dot-source it, then:
#
#   $turn = Enter-Turn -Kind game -Label "gullfjord smoke" -Group $Out
#   try { ... } finally { Exit-Turn $turn }
#
# Rules: one "game" job at a time, never beside a build; up to 2 "build" jobs together. First come, first served.
# Inside a held turn (a script that calls another factory script) Enter-Turn returns at once: FACTORY_TURN names the turn.
# A turn ends when its process ends, however it ends, so a crash or a killed shell never blocks the others.
# State: ~/.factory/turns/state.json (FACTORY_TURN_DIR overrides the folder, for tests). See turn.ps1 for -Status/-Pause.

$script:TurnMaxBuilds = 2

function Get-TurnNow { [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() }

# "pid@start": a pid alone can be reused by another process
function Get-TurnProc([int]$Id) {
    $p = Get-Process -Id $Id -ErrorAction SilentlyContinue
    if (-not $p) { return "" }
    try { "$Id@$($p.StartTime.ToUniversalTime().Ticks)" } catch { "$Id@0" }
}
function Test-TurnProc([string]$Key) { $Key -and ((Get-TurnProc ([int]($Key -split '@')[0])) -eq $Key) }

function Test-TurnHolder($h) {
    if (Test-TurnProc $h.owner) { return $true }
    # the script is gone (killed, or -NoWait): its games still count, until their time is up
    if ((Get-TurnNow) -gt $h.until) { return $false }
    foreach ($g in @($h.games)) { if (Test-TurnProc $g) { return $true } }
    $false
}

# Run $Body on the shared state while holding the file exclusively. $Body gets the state object and may change it.
function Use-TurnState([scriptblock]$Body) {
    $dir = [Environment]::GetEnvironmentVariable("FACTORY_TURN_DIR")
    if (-not $dir) { $dir = Join-Path $HOME ".factory\turns" }
    [void][IO.Directory]::CreateDirectory($dir)
    $file = Join-Path $dir "state.json"
    $stream = $null
    for ($try = 0; -not $stream; $try++) {
        try { $stream = [IO.File]::Open($file, 'OpenOrCreate', 'ReadWrite', 'None') }
        catch [IO.IOException] { if ($try -ge 600) { throw "turn state is locked: $file" }; Start-Sleep -Milliseconds 50 }
    }
    try {
        $buf = New-Object byte[] $stream.Length
        [void]$stream.Read($buf, 0, $buf.Length)
        $old = $null
        try { $old = [Text.Encoding]::UTF8.GetString($buf) | ConvertFrom-Json } catch {}   # half-written: start clean
        $state = [pscustomobject]@{
            paused  = [long]$(if ($old) { $old.paused } else { 0 })
            holders = @(@($old.holders) | Where-Object { $_ -and (Test-TurnHolder $_) })
            waiters = @(@($old.waiters) | Where-Object { $_ -and (Test-TurnProc $_.owner) })
        }
        & $Body $state
        $bytes = [Text.Encoding]::UTF8.GetBytes(($state | ConvertTo-Json -Depth 5))
        $stream.SetLength(0)
        $stream.Write($bytes, 0, $bytes.Length)
    } finally { $stream.Dispose() }
}

function Test-TurnFits([string]$Kind, $Others) {
    $o = @($Others | Where-Object { $_ })
    if ($Kind -eq "game") { return $o.Count -eq 0 }
    -not ($o | Where-Object { $_.kind -eq "game" }) -and $o.Count -lt $script:TurnMaxBuilds
}

function Enter-Turn {
    param(
        [ValidateSet("game", "build")][string]$Kind = "game",
        [string]$Label = "job",
        [string]$Group = "",      # games started with -NoWait into the same folder share a turn (host + guest)
        [int]$MaxWaitMins = 120   # paused time doesn't count
    )
    $prev = [Environment]::GetEnvironmentVariable("FACTORY_TURN")
    $me = [pscustomobject]@{ id = [guid]::NewGuid().ToString("N").Substring(0, 8); kind = $Kind; label = $Label; group = $Group
        owner = (Get-TurnProc $PID); games = @(); since = (Get-TurnNow); until = [long]0 }
    $res = @{ got = $false; nested = $false; id = $me.id; why = "" }
    $waited = 0.0; $counted = 0.0; $said = ""
    $clock = [Diagnostics.Stopwatch]::StartNew()
    try {
        while ($true) {
            Use-TurnState {
                param($st)
                $mine = @($st.holders | Where-Object { $_.id -eq $prev -or ($Group -and $_.group -eq $Group) })
                if ($mine.Count) { $res.got = $true; $res.nested = $true; $res.id = $mine[0].id; return }
                if (-not @($st.waiters | Where-Object { $_.id -eq $me.id }).Count) { $st.waiters = @($st.waiters) + $me }
                $ahead = @(foreach ($w in $st.waiters) { if ($w.id -eq $me.id) { break }; $w })
                $blocked = @($ahead | Where-Object { $_.kind -eq "game" -or $Kind -eq "game" })
                if ($st.paused) { $res.why = "paused (gaming mode); resume with turn.ps1 -Resume" }
                elseif (-not (Test-TurnFits $Kind $st.holders)) { $res.why = "running: " + (@($st.holders | ForEach-Object { "$($_.label) [$($_.id)]" }) -join ", ") }
                elseif ($blocked.Count) { $res.why = "next in line: " + $blocked[0].label }
                else {
                    $st.waiters = @($st.waiters | Where-Object { $_.id -ne $me.id })
                    $me.since = Get-TurnNow
                    $st.holders = @($st.holders) + $me
                    $res.got = $true
                }
            }
            if ($res.got) { break }
            if ($res.why -ne $said) { $said = $res.why; Write-Host "[turn] $Label is waiting; $said" }
            $before = $clock.Elapsed.TotalSeconds
            Start-Sleep -Milliseconds 1500
            if ($res.why -notlike "paused*") { $counted += $clock.Elapsed.TotalSeconds - $before }
            if ($counted -gt $MaxWaitMins * 60) { throw "no turn for $Label after $MaxWaitMins min ($($res.why)); see turn.ps1 -Status" }
        }
    } finally {
        if (-not $res.got) { Use-TurnState { param($st) $st.waiters = @($st.waiters | Where-Object { $_.id -ne $me.id }) } }
    }
    $waited = [int]$clock.Elapsed.TotalSeconds
    if ($said) { Write-Host "[turn] $Label starts after ${waited}s" }
    if (-not $res.nested) { [Environment]::SetEnvironmentVariable("FACTORY_TURN", $res.id) }
    [pscustomobject]@{ id = $res.id; nested = $res.nested; prev = $prev; waited_s = $waited }
}

# Tie a started game to the turn. It keeps the turn if this script is killed, for at most $Secs + 60 s.
function Add-TurnGame($Turn, [int]$GameId, [int]$Secs) {
    $key = Get-TurnProc $GameId
    if (-not $key) { return }
    Use-TurnState {
        param($st)
        foreach ($h in $st.holders) {
            if ($h.id -ne $Turn.id) { continue }
            $h.games = @(@($h.games) + $key | Where-Object { $_ })
            $h.until = [math]::Max([long]$h.until, (Get-TurnNow) + $Secs + 60)
        }
    }
}

# End the turn. -ToGames: this script stops waiting but its games run on, and keep the turn until they quit.
function Exit-Turn($Turn, [switch]$ToGames) {
    if (-not $Turn -or $Turn.nested) { return }
    Use-TurnState {
        param($st)
        if ($ToGames) { foreach ($h in $st.holders) { if ($h.id -eq $Turn.id) { $h.owner = "" } } }
        else { $st.holders = @($st.holders | Where-Object { $_.id -ne $Turn.id }) }
    }
    # after -ToGames the name stays set, so this script's next jobs join its own running games instead of waiting for them
    if (-not $ToGames) { [Environment]::SetEnvironmentVariable("FACTORY_TURN", $Turn.prev) }
}

# process names that mean "a build is running"; FACTORY_BUILD_PROCS="a,b" overrides them
function Test-BuildRunning {
    $names = [Environment]::GetEnvironmentVariable("FACTORY_BUILD_PROCS")
    if (-not $names) { $names = "cargo,rustc" }
    [bool](Get-Process ($names -split ',') -ErrorAction SilentlyContinue)
}

# Builds started outside the factory scripts don't take turns, and a game beside one is starved (seen: 0.1 fps).
function Wait-BuildsIdle([int]$Mins, [switch]$AllowBusy) {
    if ($Mins -le 0 -or -not (Test-BuildRunning)) { return }
    Write-Host "[turn] waiting for a build outside the queue to finish"
    $end = (Get-Date).AddMinutes($Mins)
    while ((Test-BuildRunning) -and (Get-Date) -lt $end) { Start-Sleep 3 }
    if ((Test-BuildRunning) -and -not $AllowBusy) {
        throw "a build is still running after $Mins min; not starting a starved game run (use -AllowBusy to force)"
    }
}
