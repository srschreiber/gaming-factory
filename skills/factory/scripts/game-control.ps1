# Game Factory: drive a running game step by step through its control channel (reference/debuggability.md section 2).
#
# Start the game with run-game.ps1 -NoWait and env <GAME>_CONTROL=<dir>, then:
#   game-control.ps1 -Dir <dir> -Commands "pause","step 30","shot after_30","dump after_30"
#   game-control.ps1 -Dir <dir> -File steps.txt          # one command per line, '#' comments
#   game-control.ps1 -Dir <dir> -Commands "quit" -PidFile <out>\<tag>.pid   # quit; stop that PID only if it hangs
#
# Several -Dir values (host and client) get each command in turn, so both sides stay on the same tick.
# Prints one JSON object per command: { dir, seq, cmd, ok, reply, ms }. Never touches processes other than -PidFile's.
param(
    [Parameter(Mandatory)][string[]]$Dir,
    [string[]]$Commands = @(),
    [string]$File,
    [int]$TimeoutSecs = 30,
    [string[]]$PidFile = @()
)
$ErrorActionPreference = "Stop"
if ($File) { $Commands += @(Get-Content $File | Where-Object { $_.Trim() -and -not $_.TrimStart().StartsWith('#') }) }
$seq = [int](Get-Date -UFormat %s) % 100000
# Calls in quick succession would reuse numbers and read an earlier call's ack as their own: start above every number used here.
foreach ($d in $Dir) {
    foreach ($f in "cmd.txt", "ack.txt") {
        $p = Join-Path $d $f
        $old = @()
        for ($try = 1; Test-Path $p; $try++) {
            # the game may be writing it at this very moment
            try { $old = @(Get-Content $p -ErrorAction Stop); break } catch { if ($try -ge 20) { throw }; Start-Sleep -Milliseconds 50 }
        }
        foreach ($l in $old) { if ($l -match '^\W*(\d+) ' -and [int]$Matches[1] -gt $seq) { $seq = [int]$Matches[1] } }
    }
}
$results = @()
foreach ($c in $Commands) {
    foreach ($d in $Dir) {
        $seq++
        New-Item -ItemType Directory -Force $d | Out-Null
        $ack = Join-Path $d "ack.txt"
        $sw = [Diagnostics.Stopwatch]::StartNew()
        # the game may be reading the file at this very moment: try again for a second
        for ($try = 1; ; $try++) {
            try {
                # not Add-Content: it wants to read the file too, and fails with "Stream was not readable" while the game has it open
                $f = [IO.File]::Open((Join-Path $d "cmd.txt"), "Append", "Write", "ReadWrite")
                try { $b = [Text.Encoding]::UTF8.GetBytes("$seq $c`r`n"); $f.Write($b, 0, $b.Length) } finally { $f.Dispose() }
                break
            }
            catch { if ($try -ge 20) { throw }; Start-Sleep -Milliseconds 50 }
        }
        $reply = $null
        while ($sw.Elapsed.TotalSeconds -lt $TimeoutSecs) {
            if (Test-Path $ack) {
                $line = Get-Content $ack -ErrorAction SilentlyContinue | Where-Object { $_ -match "^$seq " } | Select-Object -Last 1
                if ($line) { $reply = [string]$line; break }
            }
            Start-Sleep -Milliseconds 50
        }
        $ok = $reply -and $reply -match "^$seq ok"
        $r = [ordered]@{ dir = $d; seq = $seq; cmd = $c; ok = [bool]$ok; reply = $(if ($reply) { $reply } else { "timeout after ${TimeoutSecs}s" }); ms = [int]$sw.Elapsed.TotalMilliseconds }
        $results += $r
        $r | ConvertTo-Json -Compress
        if (-not $reply) { break }
    }
}
# after quit: give the game a moment, then stop only the PIDs we were told about
if ($Commands -contains "quit" -and $PidFile) {
    Start-Sleep 3
    foreach ($pf in $PidFile) {
        if (Test-Path $pf) {
            $id = [int](Get-Content $pf)
            if (Get-Process -Id $id -ErrorAction SilentlyContinue) { Stop-Process -Id $id -Force; "{""stopped_pid"": $id}" }
        }
    }
}
