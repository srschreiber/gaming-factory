# run-game.ps1's rule that test hosts stay on this PC (net.this_pc_only): checked with stand-in files, no game is started.
param([string]$Scripts = (Join-Path $PSScriptRoot "..\skills\factory\scripts"))
$run = Join-Path $Scripts "run-game.ps1"; $d = Join-Path ([IO.Path]::GetTempPath()) "local-$PID"
New-Item -ItemType Directory -Force "$d\game\.factory", "$d\wt\.factory", "$d\bare", "$d\exe" | Out-Null
$entry = '{ "net": { "this_pc_only": { "env": ["G_LOCAL=1"], "or_env": ["G_AUTO=1"], "hosts": "^G_HOST=[2-9]|server\\.exe$", "knows": "host listens on=" } } }'
Set-Content "$d\game\.factory\config.json" $entry; Set-Content "$d\wt\.factory\config.json" '{ "net": { "secs": 3 } }'
# the text lies across the border of two pieces of 4 MB, where a careless search would miss it
[IO.File]::WriteAllText("$d\exe\new.exe", ("x" * (4MB - 5)) + "host listens on=" + ("y" * 99)); foreach ($n in "old", "server") { [IO.File]::WriteAllText("$d\exe\$n.exe", "x" * 5MB) }
$bad = 0
function Try-Run($what, $want, $exe, $env_, $out = "$d\game\r1", [switch]$Hosts) {
    try { $got = "ok " + (@(& $run -Exe "$d\exe\$exe.exe" -Out $out -WorkDir "$d\wt" -Env $env_ -Hosts:$Hosts -CheckOnly) -join ",") } catch { $got = if ("$_" -like "REFUSED*") { "refused" } else { "$_" } }
    if ($got -eq $want) { "ok: $what" } else { "FAIL: ${what}: wanted '$want', got '$got'"; $script:bad++ }
}
Try-Run "every run gets the switch" "ok G_X=1,G_LOCAL=1" old @("G_X=1")
Try-Run "nobody can turn it off" "ok G_LOCAL=1" old @("G_LOCAL=0")
Try-Run "a new exe hosts" "ok G_LOCAL=1" new @() -Hosts
Try-Run "an old exe doesn't host" "refused" old @() -Hosts
Try-Run "found by its env" "refused" old @("G_HOST=2")
Try-Run "found by its exe" "refused" server @()
Try-Run "an old exe hosts with the old switch" "ok G_AUTO=1,G_LOCAL=1" old @("G_AUTO=1") -Hosts
Try-Run "the last value counts" "refused" old @("G_AUTO=1", "G_AUTO=0") -Hosts
$env:G_AUTO = "1"; Try-Run "the old switch comes from outside" "ok G_LOCAL=1" old @() -Hosts
Try-Run "outside on, off for this run" "refused" old @("G_AUTO=0") -Hosts; Remove-Item env:G_AUTO
Try-Run "a project without the entry is left alone" "ok G_X=1" old @("G_X=1") "$d\bare\r1" -Hosts
$env:FACTORY_TURN_DIR = "$d\turns"   # a queue of its own: the real one shows nothing of this test
try { & (Join-Path $Scripts "net-test.ps1") -Exe "$d\exe\old.exe" -Out "$d\game\n1" -HostEnv "G_HOST=2" -WorkDir "$d\wt" | Out-Null; $got = "went on" } catch { $got = "$_" }
if ($got -like "REFUSED*" -and -not (Test-Path "$d\game\n1\host.out.txt") -and -not (Test-Path "$d\turns\*")) { "ok: net-test refuses before it queues or starts anything" } else { "FAIL: net-test: $got"; $bad++ }; Remove-Item env:FACTORY_TURN_DIR
Remove-Item -Recurse -Force $d
if ($bad) { "$bad FAILED"; exit 1 } else { "all passed" }
