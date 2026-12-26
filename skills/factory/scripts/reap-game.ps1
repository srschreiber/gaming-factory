# Ends one game that a script started with -NoWait and then forgot: when its time is long over, or 60 s after the host of the
# test it belongs to has gone (a guest left alone in the lobby once held the whole PC for 25 minutes). Started hidden by
# run-game.ps1. It only ever ends the one process it was given, and checks that it is still the same one.
param([Parameter(Mandatory)][int]$GameId, [Parameter(Mandatory)][long]$Ticks, [int]$Secs = 3600, [string]$HostPid = "", [int]$Grace = 60, [string]$Log = "")
$p = Get-Process -Id $GameId -ErrorAction SilentlyContinue
if (-not $p -or $p.StartTime.ToUniversalTime().Ticks -ne $Ticks) { exit }
$h = $null
if ($HostPid -and (Test-Path $HostPid)) { $h = Get-Process -Id ([int](Get-Content $HostPid -TotalCount 1)) -ErrorAction SilentlyContinue }
$clock = [Diagnostics.Stopwatch]::StartNew(); $alone = $null
while (-not $p.WaitForExit(2000)) {
    $why = ""
    if ($h -and $h.HasExited) { if (-not $alone) { $alone = [Diagnostics.Stopwatch]::StartNew() }; if ($alone.Elapsed.TotalSeconds -ge $Grace) { $why = "its host is gone" } }
    if ($clock.Elapsed.TotalSeconds -ge $Secs) { $why = "its time was over" }
    if ($why) { Stop-Process -InputObject $p -Force -ErrorAction SilentlyContinue; if ($Log) { Add-Content $Log "$(Get-Date -Format 'HH:mm:ss') ended game $GameId after $([int]$clock.Elapsed.TotalSeconds) s: $why" -Encoding ascii }; exit }
}
