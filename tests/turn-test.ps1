# Tests the turn lock with stand-in programs (no game, no cargo): powershell -File tests\turn-test.ps1
# Uses its own state folder, so it never touches real factory jobs. Takes about 3 minutes.
$ErrorActionPreference = "Stop"
$S = (Resolve-Path (Join-Path $PSScriptRoot "..\skills\factory\scripts")).Path
$T = Join-Path ([IO.Path]::GetTempPath()) ("turn test " + [guid]::NewGuid().ToString("N").Substring(0, 6))
New-Item -ItemType Directory -Force $T | Out-Null
$env:FACTORY_TURN_DIR = "$T\turns"; $env:FACTORY_BUILD_PROCS = "fakebuild"; $env:FACTORY_TURN = $null
$env:FACTORY_MAX_GAMES = "1"   # waiting is tested with one game at a time
$env:FACTORY_MAX_BUILDS = "2"
$env:FACTORY_BATCH_SECS = "0"
$env:FACTORY_FILL_SECS = "0"
$env:FACTORY_MIX = "0"   # one kind at a time; builds beside games have their own part at the end
$shell = (Get-Process -Id $PID).Path

# a program that logs its start and end (ms) to EV_FILE and lives EV_SECS
Set-Content "$T\p.cs" @'
using System; using System.IO; using System.Threading;
class P {
    static void W(string s) {
        for (;;) { try { File.AppendAllText(Environment.GetEnvironmentVariable("EV_FILE"), s + " " + DateTime.UtcNow.Ticks / 10000 + "\n"); return; } catch (IOException) { Thread.Sleep(5); } }
    }
    static void Main(string[] a) {
        string n = a.Length > 0 ? a[0] : Environment.GetEnvironmentVariable("EV_NAME");
        Console.WriteLine("fps=60 worst=5ms"); Console.Out.Flush();
        W("start " + n);
        Thread.Sleep(1000 * int.Parse(Environment.GetEnvironmentVariable("EV_SECS")));
        W("end " + n);
    }
}
'@
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo "/out:$T\game.exe" "$T\p.cs" | Out-Null
Copy-Item "$T\game.exe" "$T\fakebuild.exe"; Copy-Item "$T\game.exe" "$T\tool.exe"

$script:bad = 0
function Check($name, $ok, $info = "") { if (-not $ok) { $script:bad++ }; "{0}  {1}  {2}" -f $(if ($ok) { "PASS" } else { "FAIL" }), $name, $info }
function Job($file, $argline, $tag) {
    $p = Start-Process $shell "-NoProfile -ExecutionPolicy Bypass -File `"$S\$file`" $argline" -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput "$T\$tag.txt" -RedirectStandardError "$T\$tag.err"
    [void]$p.Handle; $p
}
function Game($tag) { Job "run-game.ps1" "-Exe `"$T\game.exe`" -Out `"$T\out $tag`" -Tag $tag -Secs 60 -Env EV_NAME=$tag" $tag }
function Build($tag) { Job "build-check.ps1" "-Cmd `".\tool.exe $tag`" -Dir `"$T`" -Out `"$T\out $tag`" -Tag $tag" $tag }
function Fresh($secs = 4) { $env:EV_FILE = "$T\ev$([guid]::NewGuid().ToString('N')).txt"; $env:EV_SECS = "$secs" }
function Ev {
    $h = @{}
    Get-Content $env:EV_FILE -ErrorAction SilentlyContinue | ForEach-Object { $a = $_ -split ' '; if (-not $h[$a[1]]) { $h[$a[1]] = @{} }; $h[$a[1]][$a[0]] = [long]$a[2] }
    $h
}
function Overlap($a, $b) { $a.start -lt $b.end -and $b.start -lt $a.end }
function Await($ps) { foreach ($p in $ps) { if (-not $p.WaitForExit(240000)) { $p.Kill(); throw "job hung" } } }
function Until([scriptblock]$c) { for ($i = 0; $i -lt 400; $i++) { if (& $c) { return }; Start-Sleep -Milliseconds 200 }; throw "never happened: $c" }
function Status { & "$S\turn.ps1" | Out-String }

try {
    Fresh; $js = 1..4 | ForEach-Object { Game "g$_" }; Await $js
    $e = Ev; $r = @($e.Values | Sort-Object { $_.start }); $n = @(1..3 | Where-Object { $r[$_].start -lt $r[$_ - 1].end }).Count
    Check "4 games at once run one at a time" ($r.Count -eq 4 -and $n -eq 0) "ran=$($r.Count) overlaps=$n"
    Check "each run still writes its summary" (@(1..4 | Where-Object { Test-Path "$T\out g$_\g$_.summary.json" }).Count -eq 4)

    Fresh; $js = @((Build "b1"), (Build "b2"), (Build "b3")); Until { (Ev).Count -ge 2 }; $js += Game "g"; Await $js; $e = Ev
    $bs = @($e["b1"], $e["b2"], $e["b3"] | Sort-Object { $_.start })
    Check "two builds run together, the third waits" ((Overlap $bs[0] $bs[1]) -and $bs[2].start -ge [math]::Min($bs[0].end, $bs[1].end))
    Check "no game beside a build" (-not ($bs | Where-Object { Overlap $_ $e["g"] }))
    $bj = Get-Content "$T\out b3\b3.json" -Raw | ConvertFrom-Json
    Check "build result and time unchanged by waiting" ($bj.pass -and $bj.seconds -le 6) "pass=$($bj.pass) seconds=$($bj.seconds)"

    Fresh 6; $b = Build "b1"; Until { (Ev)["b1"] }; $g = Game "g"; Until { (Status) -match "waiting: game" }; $b2 = Build "b2"; Await @($b, $g, $b2); $e = Ev
    Check "a later build can't jump ahead of a waiting game" ($e["b2"].start -ge $e["g"].end)

    $env:FACTORY_BATCH_SECS = "60"
    Fresh 40; $b = Build "b1"; Until { (Ev)["b1"] }; $g = Game "g"; Until { (Status) -match "waiting: game" }; $b2 = Build "b2"; Await @($b, $g, $b2); $e = Ev
    Check "batches: a build joins a running build although a game waits" ($e["b2"].start -lt $e["b1"].end -and $e["g"].start -ge $e["b2"].end)
    $env:FACTORY_BATCH_SECS = "5"
    Fresh 50; $g0 = Game "g0"; Until { (Ev)["g0"] }; $b1 = Build "b1"; Start-Sleep 7; $g1 = Game "g1"; Until { ((Status) -match "waiting: game") }; $b2 = Build "b2"; Await @($g0, $b1, $g1, $b2) 200; $e = Ev
    Check "batches: after a while games stop joining, and then builds go together past a game that waited long" ($e["g1"].start -ge $e["b1"].end -and $e["b1"].start -ge $e["g0"].end -and $e["b2"].start -lt $e["b1"].end) "g0=$($e["g0"].start)-$($e["g0"].end) b1=$($e["b1"].start)-$($e["b1"].end) b2=$($e["b2"].start) g1=$($e["g1"].start)"
    Fresh 45; $h = Game "many"; Until { (Ev)["many"] }; $bq = Build "bq"; Until { (Status) -match "waiting: build" }; $k = Job "run-game.ps1" "-Exe `"$T\game.exe`" -Out `"$T\out many\second`" -Tag second -Secs 60 -Env EV_NAME=second" "second"; Until { (Ev)["second"] }; $o = Game "other"; Await @($h, $k, $bq, $o); $e = Ev
    Check "a further player joins its running test past everybody who waits" ($e["second"].start -lt $e["many"].end -and $e["bq"].start -ge $e["second"].end)
    $env:FACTORY_BATCH_SECS = "0"

    Fresh 40; $g = Game "dead"; Until { (Test-Path "$T\out dead\dead.pid") -and (Ev)["dead"] }; Start-Sleep 1; $env:EV_SECS = "2"
    $gp = Get-Content "$T\out dead\dead.pid"; $w = Game "next"; Until { (Status) -match "waiting: game" }
    Stop-Process -Id $g.Id -Force; Start-Sleep 4
    Check "script killed but its game still running: others keep waiting" (-not (Ev)["next"])
    Stop-Process -Id $gp -Force; $t0 = Get-Date; Await @($w)
    Check "game gone too: the turn frees itself" ((Ev)["next"].end) "done after $([int]((Get-Date) - $t0).TotalSeconds)s"

    Fresh 30; $g = Game "run"; Until { (Ev)["run"] }; $w = Game "quit"; Until { (Status) -match "waiting: game" }; Stop-Process -Id $w.Id -Force; $w.WaitForExit()
    Check "a killed waiter leaves the line" ((Status) -notmatch "waiting:")
    Stop-Process -Id (Get-Content "$T\out run\run.pid") -Force; Await @($g)

    Fresh; & "$S\turn.ps1" -Pause | Out-Null; $g = Game "p"; Until { (Status) -match "waiting: game" }; Start-Sleep 4
    Check "gaming mode holds new jobs" (-not (Ev)["p"] -and (Status) -match "PAUSED")
    & "$S\turn.ps1" -Resume | Out-Null; Await @($g); Check "resume lets them go" ((Ev)["p"].end)

    Fresh 30; $net = Job "net-test.ps1" "-Exe `"$T\game.exe`" -Out `"$T\net`" -Secs 8 -ClientDelay 1 -HostEnv EV_NAME=host -ClientEnv EV_NAME=client" "net"
    Until { (Ev)["client"] }; $env:EV_SECS = "2"; $g = Game "after"; Await @($net, $g); $e = Ev
    Check "host and client share one turn; others wait for both" ($e["host"].start -and $e["after"].start - $e["client"].start -gt 6000)
    Check "net summary written" ($null -ne (Get-Content "$T\net\net.summary.json" -Raw | ConvertFrom-Json).build_beside_s)
    Fresh 40; $nd = Start-Process $shell "-NoProfile -ExecutionPolicy Bypass -File `"$S\net-test.ps1`" -Exe `"$T\game.exe`" -Out `"$T\netdone`" -Secs 40 -HostEnv EV_NAME=dh -ClientEnv EV_NAME=dc -ClientDelay 1" -WindowStyle Hidden -PassThru; Until { (Ev)["dc"] }; $w0 = Get-Date; Start-Sleep 2; Set-Content "$T\netdone\done.txt" "done"; Await @($nd)
    Check "a net test ends as soon as its script says done" (((Get-Date) - $w0).TotalSeconds -lt 20 -and (Test-Path "$T\netdone\net.summary.json")) "$([int]((Get-Date) - $w0).TotalSeconds) s of 40"

    Fresh 8; $a = Job "run-game.ps1" "-Exe `"$T\game.exe`" -Out `"$T\duo`" -Tag h -NoWait -Env EV_NAME=h" "h"; Await @($a)
    $b = Job "run-game.ps1" "-Exe `"$T\game.exe`" -Out `"$T\duo`" -Tag c -NoWait -Env EV_NAME=c" "c"; Await @($b); $g = Game "solo"; Await @($g); $e = Ev
    Check "-NoWait pair runs together, others wait for both" ((Overlap $e["h"] $e["c"]) -and $e["solo"].start -ge $e["c"].end)

    Fresh; Set-Content "$T\cfg.json" @'
{"build":{"exe":"x"},"run":{"workdir":"{wt}","base_env":["EV_NAME=prof"],"forbidden_env":[],"fail_patterns":["zzz"],"flow_markers":["fps="],
 "fps_regex":"fps=([\\d.]+)","worst_regex":"worst=([\\d.]+)ms","profiles":{"smoke":{"secs":20,"env":[]},
 "tool":{"command":"& \"{skill}/scripts/run-game.ps1\" -Exe \"{exe}\" -Out \"{out}/in\" -Secs 20 -Env EV_NAME=inner"}}}}
'@
    $js = @("smoke", "tool" | ForEach-Object { Job "run-profile.ps1" "-Config `"$T\cfg.json`" -Profile $_ -Out `"$T\p $_`" -Exe `"$T\game.exe`" -Wt `"$T`"" "prof$_" }); Await $js; $e = Ev
    Check "profiles take turns; a tool's own game runs don't deadlock" ($e["prof"].end -and $e["inner"].end -and -not (Overlap $e["prof"] $e["inner"]))
    $pj = Get-Content "$T\p smoke\smoke.summary.json" -Raw | ConvertFrom-Json
    Check "profile summary has the turn info" ($null -ne $pj.turn.build_beside_s) ($pj.turn | ConvertTo-Json -Compress)

    Fresh; $x = Start-Process "$T\fakebuild.exe" "stray" -WindowStyle Hidden -PassThru; $g = Game "g"; Await @($g); $e = Ev
    Check "waits for a build started outside the scripts" ($e["g"].start -ge $e["stray"].end)
    Fresh 8; $g = Game "g"; Until { (Ev)["g"] }; $x = Start-Process "$T\fakebuild.exe" "stray" -WindowStyle Hidden -PassThru; Await @($g, $x)
    Check "reports a build that started mid-run" ((Get-Content "$T\out g\g.turn.json" -Raw | ConvertFrom-Json).build_beside_s -gt 0)

    $r = Job "turn.ps1" "-Run `"cmd /c exit 3`"" "rc"; Await @($r); Check "turn.ps1 -Run passes the exit code on" ($r.ExitCode -eq 3) "code=$($r.ExitCode)"
    # seats go to who waited longest, whoever looks first
    Fresh 30; $js = @((Build "a1"), (Build "a2")); Until { (Ev).Count -ge 2 }; foreach ($q in "q1", "q2", "q3", "q4") { $js += Build $q; Until { (Status) -match "waiting: build\s+$q" -or @([regex]::Matches((Status), "waiting: build")).Count -ge [int]$q.Substring(1) } }; Await $js 200; $e = Ev
    Check "builds start in the order they came" ($e.q1.start -le $e.q3.start -and $e.q2.start -le $e.q3.start -and $e.q1.start -le $e.q4.start -and $e.q2.start -le $e.q4.start) "q1 $($e.q1.start) q2 $($e.q2.start) q3 $($e.q3.start) q4 $($e.q4.start)"
    # first.txt: what a release waits for goes before the others
    Set-Content "$T\turns\first.txt" "# the release", "fast"
    Fresh 30; $js = @((Build "a1"), (Build "a2")); Until { (Ev).Count -ge 2 }; foreach ($q in "s1", "s2", "s3", "fast1") { $n = @([regex]::Matches((Status), "waiting: build")).Count; $js += Build $q; Until { @([regex]::Matches((Status), "waiting: build")).Count -gt $n -or (Ev)[$q] } }; Await $js 200; $e = Ev
    Check "a job of the release goes first" ($e.fast1.start -lt $e.s3.start -and $e.fast1.start -lt [math]::Max($e.s1.start, $e.s2.start) + 3000) "s1 $($e.s1.start) s2 $($e.s2.start) s3 $($e.s3.start) fast1 $($e.fast1.start)"
    # builds and games of the release beside others: nobody may wait for each other in a ring
    $env:FACTORY_BATCH_SECS = "5"; Fresh 20; $js = @(Game "g0"); Until { (Ev)["g0"] }; foreach ($j in "n1", "fast2", "fast3", "fast4") { $js += Build $j }; $js += Game "fastg"; $js += Game "ng"; Await $js; $e = Ev
    Check "release and other jobs, builds and games: all get their turn" (@("g0", "n1", "fast2", "fast3", "fast4", "fastg", "ng" | Where-Object { -not $e[$_].end }).Count -eq 0) "ran=$($e.Count)"
    Remove-Item "$T\turns\first.txt"
    # a long game of the batch: short ones fill the free seats beside it, until the fill time is over, then the build comes
    $mg = $env:FACTORY_MAX_GAMES; $env:FACTORY_MAX_GAMES = "4"; $env:FACTORY_BATCH_SECS = "3"; $env:FACTORY_FILL_SECS = "25"; Fresh 45; $js = @(Game "long"); Until { (Ev)["long"] }; $env:EV_SECS = "2"; $js += Build "b"; Start-Sleep 9; $js += Game "short"; Start-Sleep 24; $js += Game "late"; Await $js; $e = Ev
    Check "short games fill the seats beside a long one" ($e.short.end -and $e.short.end -lt $e.long.end)
    Check "but not for ever: the build goes before a game that came late" ($e.b.start -ge $e.long.end -and $e.late.start -ge $e.b.end) "long ends $($e.long.end) b $($e.b.start) late $($e.late.start)"
    $env:FACTORY_FILL_SECS = "0"; $env:FACTORY_MAX_GAMES = $mg
    $env:FACTORY_MIX = $null; Fresh 40; $g = Game "mg"; Until { (Ev)["mg"] }; $b = Build "mb"; Await @($g, $b); $e = Ev
    Check "a build runs beside a game, unless mixing is off" (Overlap $e["mg"] $e["mb"])
    $env:FACTORY_NOMIX = "1"; Fresh 40; $g = Game "ng"; Until { (Ev)["ng"] }; $b = Build "nb"; Await @($g, $b); $e = Ev; $env:FACTORY_NOMIX = $null
    Check "a build that measures time stays apart from games" (-not (Overlap $e["ng"] $e["nb"]))

    Check "nothing left behind" ((Status) -match "running: nothing" -and (Status) -notmatch "waiting:")
    if (-not $script:bad) { $done = $true }
} finally {
    Get-Process game, fakebuild, tool -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$T\*" } | Stop-Process -Force
    if ($done) { Start-Sleep 1; Remove-Item $T -Recurse -Force -ErrorAction SilentlyContinue } else { "files: $T" }
}
"failed: $script:bad"
exit $script:bad
