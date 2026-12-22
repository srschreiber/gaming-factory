$r = Join-Path $PSScriptRoot "..\skills\factory\scripts\reap-game.ps1"; $d = Join-Path ([IO.Path]::GetTempPath()) "reap-$PID"; New-Item -ItemType Directory -Force $d | Out-Null
function Nap($s) { Start-Process powershell "-NoProfile -Command Start-Sleep $s" -WindowStyle Hidden -PassThru }
function Reap($g, $more) { Start-Process powershell "-NoProfile -ExecutionPolicy Bypass -File `"$r`" -GameId $($g.Id) -Ticks $($g.StartTime.ToUniversalTime().Ticks) $more" -WindowStyle Hidden }
$hst = Nap 8; Set-Content "$d\host.pid" $hst.Id; $guest = Nap 100; Reap $guest "-Secs 90 -Grace 4 -HostPid `"$d\host.pid`" -Log `"$d\log.txt`""
$old = Nap 100; Reap $old "-Secs 6"; $fine = Nap 100; Reap $fine "-Secs 90 -HostPid `"$d\none.pid`""
Start-Sleep 6; "guest alive while its host lives: $(-not $guest.HasExited)"; Start-Sleep 14
"guest ended after its host: $($guest.HasExited)"; "game over its time ended: $($old.HasExited)"; "a normal game goes on: $(-not $fine.HasExited)"; Get-Content "$d\log.txt"
Stop-Process -Id $fine.Id; Remove-Item -Recurse -Force $d
