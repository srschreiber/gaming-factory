# Game Factory: take turns on this PC. Dot-source it, then:
#
#   $turn = Enter-Turn -Kind game -Label "gullfjord smoke" -Group $Out
#   try { ... } finally { Exit-Turn $turn }
#
# Rules: up to 4 "game" jobs together, up to 3 "build" jobs together; beside games at most 2 builds at idle priority (a game beside a normal build was
# seen at 0.1 fps). First come, first served: a free seat goes to who has waited longest, whoever looks first.
# A game job can ask for the PC alone, with a reason: -Alone "<why>", or FACTORY_ALONE="<why>" for scripts without that
# switch (net-test.ps1). Speed tests (perf, bench, speed in the label) always run alone. Jobs that shared say with whom.
# Inside a held turn (a script that calls another factory script) Enter-Turn returns at once: FACTORY_TURN names the turn.
# A turn ends when its process ends, however it ends, so a crash or a killed shell never blocks the others.
# State: ~/.factory/turns/state.json (FACTORY_TURN_DIR overrides the folder, for tests). See turn.ps1 for -Status/-Pause.

$script:TurnMaxBuilds = if ($env:FACTORY_MAX_BUILDS) { [int]$env:FACTORY_MAX_BUILDS } else { 3 }   # 8 threads were 40 % busy with one, and small test builds waited half an hour behind long ones
$script:TurnBatchSecs = if ($env:FACTORY_BATCH_SECS) { [int]$env:FACTORY_BATCH_SECS } else { 300 }
# a long job of a batch would leave the other seats empty until it ends: this long after the batch began they may still be filled
$script:TurnFillSecs = if ($env:FACTORY_FILL_SECS) { [int]$env:FACTORY_FILL_SECS } else { 900 }
# a job that wants the PC alone empties it for everybody: it waits longer before it may hold the others up
$script:TurnAloneSecs = if ($env:FACTORY_ALONE_SECS) { [int]$env:FACTORY_ALONE_SECS } else { 1800 }
$script:TurnMaxGames = if ($env:FACTORY_MAX_GAMES) { [int]$env:FACTORY_MAX_GAMES } else { 4 }

# Nothing new starts beside running jobs while less memory than this is free (2027-01-01 11:06: six games of 4 GB and three builds left
# 0.8 GB, link.exe could not start and programs stood still). Free = RAM and page file together, what Windows can still hand out.
$script:TurnMinFreeGB = if ($env:FACTORY_MIN_FREE_GB) { [double]$env:FACTORY_MIN_FREE_GB } else { 9 }
function Get-TurnFreeGB { try { (Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).FreeVirtualMemory / 1MB } catch { 999 } }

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
        catch [IO.IOException] { if ($try -ge 3000) { throw "turn state is locked: $file" }; Start-Sleep -Milliseconds (Get-Random -Minimum 20 -Maximum 140) } # minutes, not 30 s: 15 waiting at once starved each other (2026-12-26)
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
            batch   = [long]$(if ($old -and $old.PSObject.Properties["batch"]) { $old.batch } else { 0 })   # when the running batch began
        }
        & $Body $state
        $bytes = [Text.Encoding]::UTF8.GetBytes(($state | ConvertTo-Json -Depth 5))
        $stream.SetLength(0)
        $stream.Write($bytes, 0, $bytes.Length)
    } finally { $stream.Dispose() }
}

# A game entry without "alone" was written by an older script, which expects the PC for itself.
function Test-TurnAlone($h) {
    if ($h.kind -ne "game") { return $false }
    if (-not $h.PSObject.Properties["alone"]) { return $true }
    [bool]$h.alone
}
# Builds beside games (2026-12-25: with 2 games the CPU was 37 to 77 % busy while six builds waited): builds run at idle priority, so a
# game always has the CPU first; at most $TurnMixBuilds of them beside games, none beside a job that wants to be alone. A build with
# FACTORY_NOMIX=1 (tests that measure time) stays apart; FACTORY_MIX=0 switches it off for all.
$script:TurnMix = $env:FACTORY_MIX -ne "0"
$script:TurnMixBuilds = 2
function Test-TurnMixes($h) { [bool]($script:TurnMix -and $h.PSObject.Properties["mix"] -and $h.mix) }
function Test-TurnTogether($a, $b) {
    if ((Test-TurnAlone $a) -or (Test-TurnAlone $b)) { return $false }
    $a.kind -eq $b.kind -or ((Test-TurnMixes $a) -and (Test-TurnMixes $b))
}

function Test-TurnFits($Me, $Others) {
    $o = @($Others | Where-Object { $_ })
    foreach ($h in $o) { if (-not (Test-TurnTogether $Me $h)) { return $false } }
    $builds = @($o | Where-Object { $_.kind -eq "build" }).Count; $games = @($o | Where-Object { $_.kind -eq "game" }).Count
    if ($Me.kind -eq "game") { return $games -lt $script:TurnMaxGames -and ($games -or $builds -le $script:TurnMixBuilds) }
    # what a release waits for (first.txt) may take one seat more than the others
    $builds -lt $(if ($games) { $script:TurnMixBuilds } else { $script:TurnMaxBuilds }) + $(if ($Me.PSObject.Properties["first"] -and $Me.first) { 1 } else { 0 })
}

# who else had a turn at the same time as this one, so far
function Get-TurnShared($Turn) {
    $r = @{ with = @() }
    Use-TurnState { param($st) foreach ($h in $st.holders) { if ($h.id -eq $Turn.id) { $r.with = @($h.shared | Where-Object { $_ }) } } }
    , @($r.with)
}

# What goes before all others of its kind: a job whose label, folder or build folder contains one of the lines of first.txt
# (beside state.json), e.g. the branches a release waits for. No file: everybody in the order they came.
function Test-TurnFirst([string]$What) {
    $dir = if ($env:FACTORY_TURN_DIR) { $env:FACTORY_TURN_DIR } else { Join-Path $HOME ".factory\turns" }
    $file = Join-Path $dir "first.txt"
    if (-not (Test-Path $file)) { return $false }
    foreach ($l in Get-Content $file) { if ($l.Trim() -and -not $l.StartsWith("#") -and $What.IndexOf($l.Trim(), [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true } }
    $false
}

function Enter-Turn {
    param(
        [ValidateSet("game", "build")][string]$Kind = "game",
        [string]$Label = "job",
        [string]$Group = "",      # games started with -NoWait into the same folder share a turn (host + guest)
        [int]$MaxWaitMins = 900,  # paused time doesn't count
        [string]$Alone = "",       # why this job needs the PC for itself
        [string]$Folder = ""      # where this run writes; a run that writes into a folder inside it belongs to it
    )
    if (-not $Alone) { $Alone = [Environment]::GetEnvironmentVariable("FACTORY_ALONE") }
    if (-not $Alone -and ($Label -replace 'issue-speed', '') -match 'perf|bench|speed') { $Alone = "speed test" }
    if ($Kind -ne "game") { $Alone = "" }
    $prev = [Environment]::GetEnvironmentVariable("FACTORY_TURN")
    $me = [pscustomobject]@{ id = [guid]::NewGuid().ToString("N").Substring(0, 8); kind = $Kind; label = $Label; folder = $(if ($Folder) { [IO.Path]::GetFullPath($Folder) } else { "" }); group = $Group
        owner = (Get-TurnProc $PID); games = @(); alone = "$Alone"; shared = @(); since = (Get-TurnNow); until = [long]0
        mix = [bool]($script:TurnMix -and $env:FACTORY_NOMIX -ne "1")
        first = [bool](Test-TurnFirst (@($Label, $Folder, [Environment]::GetEnvironmentVariable("CARGO_TARGET_DIR"), $Group) -join " ")) }
    $res = @{ got = $false; nested = $false; id = $me.id; why = "" }
    $waited = 0.0; $counted = 0.0; $said = ""
    $clock = [Diagnostics.Stopwatch]::StartNew()
    try {
        while ($true) {
            $free = Get-TurnFreeGB
            Use-TurnState {
                param($st)
                $mine = @($st.holders | Where-Object { $_.id -eq $prev -or ($Group -and $_.group -eq $Group) })
                if ($mine.Count -and $Alone -and -not (Test-TurnAlone $mine[0])) { $res.late = $true }
                if ($mine.Count) { $res.got = $true; $res.nested = $true; $res.id = $mine[0].id; return }
                if (-not @($st.waiters | Where-Object { $_.id -eq $me.id }).Count) { 
                    # one line for all: a job of the release goes in behind the last such job and before all others. Who stands
                    # at the head is never held up by the line, so nobody can wait for each other in a ring.
                    $isFirst = { param($w) $w.PSObject.Properties["first"] -and $w.first }
                    $st.waiters = if ($me.first) { @($st.waiters | Where-Object { & $isFirst $_ }) + $me + @($st.waiters | Where-Object { -not (& $isFirst $_) }) } else { @($st.waiters) + $me }
                }
                $ahead = @(foreach ($w in $st.waiters) { if ($w.id -eq $me.id) { break }; $w })
                $blocked = @($ahead | Where-Object { -not (Test-TurnTogether $me $_) })
                # Batches: while jobs of my kind run, I may join them although the other kind waits, so that builds run with
                # builds and games with games instead of taking turns one by one. Nobody is passed over for longer than this.
                if ($blocked.Count -and @($st.holders).Count -and -not @($blocked | Where-Object { (Get-TurnNow) - $_.since -ge $(if (Test-TurnAlone $_) { $script:TurnAloneSecs } else { $script:TurnBatchSecs }) }).Count) { $blocked = @() }
                # All jobs of this kind go in one batch, however long the other kind has waited: for this long after the batch began
                # nobody holds them up, then nobody new joins and the other kind has its batch. Only a job that wants to be
                # alone and has waited its time stops a batch.
                if ($blocked.Count -and @($st.holders).Count -and (Get-TurnNow) - $st.batch -lt $script:TurnBatchSecs -and -not @($blocked | Where-Object { (Test-TurnAlone $_) -and (Get-TurnNow) - $_.since -ge $script:TurnAloneSecs }).Count) { $blocked = @() }
                # The batch is over, but one of its first jobs still runs: short ones may use the free seats beside it. Nobody could
                # start anything else until it ends. Once those first jobs are gone, or after TurnFillSecs, nobody new joins.
                $old = @($st.holders | Where-Object { $_.since -lt $st.batch + $script:TurnBatchSecs })
                if ($blocked.Count -and $old.Count -and (Get-TurnNow) - $st.batch -lt $script:TurnFillSecs -and -not @($blocked | Where-Object { (Test-TurnAlone $_) -and (Get-TurnNow) - $_.since -ge $script:TurnAloneSecs }).Count) { $blocked = @() }
                # one more player for a test that already runs (its folder lies inside that run's folder, e.g. run7\second): in at
                # once, over the limit too, or the players who are in time out waiting for it
                $kin = $me.kind -eq "game" -and $me.folder -and @($st.holders | Where-Object { $_.kind -eq "game" -and $_.folder -and $me.folder.StartsWith($_.folder.TrimEnd("\") + "\", "OrdinalIgnoreCase") }).Count
                if ($kin) { $blocked = @() }
                # seats go to who has waited longest: one of my kind who waits before me and could go in now gets the free seat first
                $first = @($ahead | Where-Object { $_.kind -eq $me.kind -and (Test-TurnTogether $me $_) })
                $seats = if ($me.kind -eq "game") { $script:TurnMaxGames } else { $script:TurnMaxBuilds }
                $line = -not $kin -and $first.Count -and @($st.holders | Where-Object { $_.kind -eq $me.kind }).Count + $first.Count -ge $seats
                if ($st.paused) { $res.why = "paused (gaming mode); resume with turn.ps1 -Resume" }
                elseif (-not $kin -and @($st.holders).Count -and $free -lt $script:TurnMinFreeGB) { $res.why = "little memory free; waiting for a running job to end" }
                elseif (-not $kin -and -not (Test-TurnFits $me $st.holders)) { $res.why = "running: " + (@($st.holders | ForEach-Object { "$($_.label) [$($_.id)]" }) -join ", ") }
                # a game waits for one of the builds to end: no further build takes the seat it needs
                elseif ($me.kind -eq "build" -and -not $me.first -and @($ahead | Where-Object { $_.kind -eq "game" -and (Test-TurnTogether $me $_) }).Count -and @($st.holders | Where-Object { $_.kind -eq "build" }).Count -ge $script:TurnMixBuilds) { $res.why = "a game goes first" }
                elseif ($blocked.Count) { $res.why = "next in line: " + $blocked[0].label }
                elseif ($line) { $res.why = "next in line: " + $first[0].label }
                else {
                    $st.waiters = @($st.waiters | Where-Object { $_.id -ne $me.id })
                    $me.since = Get-TurnNow
                    if (-not @($st.holders).Count) { $st.batch = Get-TurnNow }
                    if ($Kind -eq "game") {
                        $me.shared = @($st.holders | ForEach-Object { $_.label })
                        foreach ($h in $st.holders) { $h.shared = @(@($h.shared) + $Label | Where-Object { $_ }) }
                    }
                    $st.holders = @($st.holders) + $me
                    $res.got = $true
                }
            }
            if ($res.got) { break }
            if ($res.why -ne $said) { $said = $res.why; Write-Host "[turn] $Label is waiting; $said" }
            $before = $clock.Elapsed.TotalSeconds
            Start-Sleep -Milliseconds (1500 + (Get-Random -Maximum 2500))
            if ($res.why -notlike "paused*") { $counted += $clock.Elapsed.TotalSeconds - $before }
            if ($counted -gt $MaxWaitMins * 60) { throw "no turn for $Label after $MaxWaitMins min ($($res.why)); see turn.ps1 -Status" }
        }
    } finally {
        if (-not $res.got) { Use-TurnState { param($st) $st.waiters = @($st.waiters | Where-Object { $_.id -ne $me.id }) } }
    }
    $waited = [int]$clock.Elapsed.TotalSeconds
    if ($said) { Write-Host "[turn] $Label starts after ${waited}s" }
    if ($waited -ge 60 -and -not $res.nested) { try { Add-Content (Join-Path $HOME ".factory\turns\waits.csv") "$(Get-Date -Format 'yyyy-MM-dd HH:mm'),$Kind,$($Label -replace ',', ' '),$waited,$([int]($waited - $counted))" -Encoding ascii } catch { } }  # started, kind, job, seconds waited, of them paused
    if ($Alone -and -not $res.nested) { Write-Host "[turn] $Label has the PC alone: $Alone" }
    if ($res.late) { Write-Host "[turn] $Label asked to be alone, but the turn it runs in is shared; ask when that turn starts" }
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
    $with = Get-TurnShared $Turn
    if ($with.Count) { Write-Host "[turn] shared the PC with: $($with -join ', '). If this run looks slowed down, repeat it with -Alone `"<why>`"" }
    Use-TurnState {
        param($st)
        foreach ($h in $st.holders) { if ($h.id -eq $Turn.id -and -not $ToGames) { try { Add-Content (Join-Path $HOME ".factory\turns\ran.csv") "$(Get-Date -Format 'yyyy-MM-dd HH:mm'),$($h.kind),$($h.label -replace ',', ' '),$((Get-TurnNow) - $h.since)" -Encoding ascii } catch { } } }  # ended, kind, job, seconds it ran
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
    # a build in the queue that runs beside games is no reason to wait, also when it starts while we wait
    $q = @{ n = 0 }; function Test-OwnBuild { $q.n = 0; Use-TurnState { param($st) $q.n = @($st.holders | Where-Object { $_.kind -eq "build" -and (Test-TurnMixes $_) }).Count }; [bool]$q.n }
    if (Test-OwnBuild) { return }
    if ($Mins -le 0 -or -not (Test-BuildRunning)) { return }
    Write-Host "[turn] waiting for a build outside the queue to finish"
    $end = (Get-Date).AddMinutes($Mins)
    while ((Test-BuildRunning) -and (Get-Date) -lt $end) { if (Test-OwnBuild) { return }; Start-Sleep 3 }
    if ((Test-BuildRunning) -and -not $AllowBusy) {
        throw "a build is still running after $Mins min; not starting a starved game run (use -AllowBusy to force)"
    }
}
