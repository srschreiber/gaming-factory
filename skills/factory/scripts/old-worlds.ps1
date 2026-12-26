# Game Factory: play old worlds with a new build, so that what only time shows is seen before players see it.
#
#   old-worlds.ps1 -Exe <path> -Worlds <dir> -Out <dir> [-Secs 240] [-Env "K=V","SAVES={save}"] [-Only name] [-Keep]
#
# Each folder in -Worlds is one world's save folder. It is copied to <Out>\<name>\save and the copy is played; "{save}" and
# "{out}" in -Env stand for those folders. Worlds only get older with -Keep: then the played copy becomes the new old world,
# and the one before it stays beside it as <name>.before (folders ending in .before are never played).
# -Keep does so only for a run without failures. Writes <Out>\old-worlds.json. Takes turns like every run (run-game.ps1).

param(
    [Parameter(Mandatory)][string]$Exe,
    [Parameter(Mandatory)][string]$Worlds,
    [Parameter(Mandatory)][string]$Out,
    [int]$Secs = 240,
    [string[]]$Env = @(),
    [string[]]$FailPattern = @("panicked at", "thread '.*' panicked", "\bFATAL\b", "game stood still"),
    [string]$Only,
    [switch]$Keep
)

$ErrorActionPreference = "Stop"
$found = @(Get-ChildItem $Worlds -Directory | Where-Object { $_.Name -notlike "*.before" -and (-not $Only -or $_.Name -eq $Only) })
if (-not $found) { throw "no world in $Worlds" }
$all = foreach ($w in $found) {
    $o = Join-Path $Out $w.Name
    if (Test-Path "$o\save") { Remove-Item -Recurse -Force "$o\save" }
    New-Item -ItemType Directory -Force $o | Out-Null
    Copy-Item -Recurse $w.FullName "$o\save"
    $fs = $o -replace '\\', '/'
    $vars = $Env | ForEach-Object { $_ -replace '\{save\}', "$fs/save" -replace '\{out\}', $fs }
    & (Join-Path $PSScriptRoot "run-game.ps1") -Exe $Exe -Out $o -Secs $Secs -Env $vars -Tag "old" -WorkDir $o -FailPattern $FailPattern | Out-Null
    $s = Get-Content "$o\old.summary.json" -Raw | ConvertFrom-Json
    # the worlds only: logs and backups lie beside them and once made a world look a third of its size
    $size = { param($d) [math]::Round((Get-ChildItem $d -Recurse -File | Where-Object { $_.Name -notmatch "\.(log|old|bak|tmp|\d+)$" -and $_.FullName -notmatch "backup" } | Measure-Object Length -Sum).Sum / 1kb) }
    $ok = -not $s.fail_hits -and (-not $s.exited_early -or $s.exit_code -eq 0)
    $r = [ordered]@{ world = $w.Name; ok = $ok; seconds = $s.seconds; fail_hits = $s.fail_hits; warnings = $s.warn_count; errors = $s.error_count
        fps_avg = $s.fps_avg; worst_ms_p95 = $s.worst_ms_p95; save_kb_before = (& $size $w.FullName); save_kb_after = (& $size "$o\save"); log = "$o\old.out.txt"; aged = $false }
    if ($Keep -and $ok) {
        $before = "$($w.FullName).before"
        if (Test-Path $before) { Remove-Item -Recurse -Force $before }
        Move-Item $w.FullName $before
        Copy-Item -Recurse "$o\save" $w.FullName
        $r.aged = $true
    }
    [pscustomobject]$r
}
ConvertTo-Json @($all) -Depth 4 | Set-Content -Encoding utf8 (Join-Path $Out "old-worlds.json")
$all | Format-Table world, ok, fail_hits, warnings, errors, fps_avg, worst_ms_p95, save_kb_before, save_kb_after, aged -AutoSize
if (@($all | Where-Object { -not $_.ok }).Count) { exit 1 }
