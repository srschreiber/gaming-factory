# The promo exception of crew.ps1: counts only between its dates, ends by itself, sees a used reset. Uses a folder of its own.
$ErrorActionPreference = "Stop"
$crew = Join-Path $PSScriptRoot "..\skills\crew\scripts\crew.ps1"
$dir = Join-Path ([IO.Path]::GetTempPath()) "crew-promo-test-$PID"; New-Item -ItemType Directory -Force $dir | Out-Null
$bad = 0
function T([string]$name, [bool]$ok, $out) { if ($ok) { "ok   $name" } else { $script:bad++; "FAIL $name`n$($out -join "`n")" } }
function At([string]$d) { ([DateTimeOffset]$d).ToUnixTimeSeconds() }
function Ask($when, $h5, $week, $left, $project) { @(& $crew -Used5h $h5 -Left5hMins 200 -UsedWeek $week -LeftWeekHours $left -Workers 6 -Project $project -StateDir $dir -Now (At $when)) }
try {
    $o = Ask "2030-01-02T12:00:00Z" 10 10 150 "none"; T "no promo file: nothing said" (-not ($o -match "PROMO")) $o
    '{"name":"test","starts":"2030-01-01T00:00:00Z","ends":"2030-01-14T00:00:00Z","most":8,"reset_by":"2030-01-05T08:00:00Z","reset_plan":"2030-01-05T02:00:00Z","reset_where":"Settings"}' | Set-Content (Join-Path $dir "promo.json")
    $o = Ask "2029-12-31T12:00:00Z" 10 10 150 "early"; T "before it starts: normal" (-not ($o -match "PROMO")) $o
    $o = Ask "2030-01-02T02:00:00Z" 10 23 150 "a"; T "inside: exception, early end of the week" (($o -match "PROMO EXCEPTION").Count -and ($o -match "1 points of the week") -and ($o -match "reset in 72 h")) $o
    T "inside: not asked for the reset too early" (-not ($o -match "ASK THE USER")) $o
    foreach ($m in 0, 20, 40) { $h = 10 + $m / 10; $o = @(& $crew -Used5h $h -Left5hMins (200 - $m) -UsedWeek 60 -LeftWeekHours 150 -Workers 2 -Project "w" -StateDir $dir -Now ((At "2030-01-02T02:00:00Z") + $m * 60)) }; T "a week that runs dry before a reset by hand does not hold back" ([bool]($o -match "suggests ADD")) $o
    T "unused reset: two budgets, and only the user can press it" (($o -match "35 points of this week \+ 95 of a fresh one = 130") -and ($o -match "to lose nothing: at least") -and ($o -match "at 95 % of every window: press it about") -and ($o -match "never starts by itself")) $o
    $o = Ask "2030-01-03T02:00:00Z" 10 91 126 "a"; T "week nearly full: ask for the reset" ([bool]($o -match "ASK THE USER")) $o
    $o = Ask "2030-01-03T04:00:00Z" 1 2 124 "a"; T "week fell: reset is used, normal end" (($o -match "is used") -and -not ($o -match "fresh one") -and ($o -match "reset in 124 h") -and -not ($o -match "ASK")) $o
    $o = Ask "2030-01-05T03:00:00Z" 10 40 80 "b"; T "planned hour reached: ask" ([bool]($o -match "ASK THE USER")) $o
    $o = Ask "2030-01-06T03:00:00Z" 10 40 60 "b"; T "chance gone: normal week, still a promo" (($o -match "PROMO EXCEPTION") -and ($o -match "reset in 60 h") -and -not ($o -match "ASK")) $o
    $o = Ask "2030-01-14T00:10:00Z" 10 40 60 "b"; T "over: normal again by itself" (($o -match "PROMO over") -and -not ($o -match "EXCEPTION")) $o
    $env:FACTORY_TURN_DIR = Join-Path $dir "turns"; New-Item -ItemType Directory -Force $env:FACTORY_TURN_DIR | Out-Null
    function Slow($project, $workers) { foreach ($m in 0, 20, 40) { $h = 10 + $m / 10; $o = @(& $crew -Used5h $h -Left5hMins (200 - $m) -UsedWeek 10 -LeftWeekHours 20 -Workers $workers -Project $project -StateDir $dir -Now ((At "2030-02-02T02:00:00Z") + $m * 60)) }; $o }
    $o = Slow "g1" 2; T "behind the goal with a free PC: too few helpers" (($o -match "BEHIND by") -and ($o -match "TOO FEW HELPERS")) $o
    $n = At "2030-02-02T02:10:00Z"; "{`"paused`":0,`"holders`":[],`"waiters`":[{`"since`":$n},{`"since`":$n},{`"since`":$n}]}" | Set-Content (Join-Path $env:FACTORY_TURN_DIR "state.json")
    $o = Slow "g2" 2; T "behind with a full PC: says so" (($o -match "PC FULL: 3") -and -not ($o -match "TOO FEW")) $o
    $o = Slow "g3" 4; T "behind at the helper limit: says so" ([bool]($o -match "HELPER LIMIT: 4 of 4")) $o
    $env:FACTORY_TURN_DIR = $null
    $f = Get-Content (Join-Path $dir "b.csv"); T "readings kept, one header" ($f.Count -eq 4 -and @($f -match "^time").Count -eq 1) $f
} finally { Remove-Item -Recurse -Force $dir }
"$bad failed"; exit $bad
