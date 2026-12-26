# Game Factory: summarise one run's logs into <Out>\<Tag>.summary.json (and print it).
# Counts fail-pattern hits, warnings/errors, and pulls fps numbers if the log has them.
param(
    [string[]]$Logs,
    [string]$Tag = "run",
    [string]$Out,
    [string[]]$FailPattern = @("panicked at"),
    [switch]$ExitedEarly,
    [int]$ExitCode = -1,
    [int]$Secs = 0,
    [string]$FpsRegex = 'fps=([\d.]+)',
    [string]$WorstRegex = 'worst=([\d.]+)ms',
    [int]$SkipSamples = 5   # warm-up: loading hitches in the first samples are not frame-time regressions
)
$lines = foreach ($l in $Logs) { if (Test-Path $l) { Get-Content $l } }
$lines = @($lines | ForEach-Object { [string]$_ })
$fails = @($lines | Where-Object { $l = $_; $FailPattern | Where-Object { $l -match $_ } })
$warn = @($lines | Where-Object { $_ -match '\bWARN\b' })
$err = @($lines | Where-Object { $_ -match '\bERROR\b' })
$fps = @(foreach ($l in $lines) { if ($l -match $FpsRegex) { [double]$matches[1] } })
$fps = @($fps | Select-Object -Skip $SkipSamples)
$worstAll = @(foreach ($l in $lines) { if ($l -match $WorstRegex) { [double]$matches[1] } })
$worst = @($worstAll | Select-Object -Skip $SkipSamples)
# the skipped warm-up samples hold load hitches (e.g. a race-start world build): report them separately, never hide them
$warmWorst = $(if ($worstAll.Count) { ($worstAll | Select-Object -First $SkipSamples | Measure-Object -Maximum).Maximum } else { $null })
# engine frame counter (Bevy: "frame_count : N" every 10 s): proves the game kept running. A starved or frozen run
# still "passes" log checks, so judges and net-test look at frames_per_10s_min.
$fc = @(foreach ($l in $lines) { if ($l -match 'frame_count\s*:\s*([\d.]+)') { [double]$matches[1] } })
$fcStep = @(for ($i = 1; $i -lt $fc.Count; $i++) { $fc[$i] - $fc[$i - 1] })
# games that log their own counter instead ("[t=12.3s f=456 ..." at line start, e.g. Gullfjord): frames per 10 s
# from those, after the first 30 s, so the "kept running" check never reads null for them
if (-not $fc.Count) {
    $tf = @(foreach ($l in $lines) { if ($l -match '^\[t=([\d.]+)s f=(\d+)') { , @([double]$matches[1], [double]$matches[2]) } })
    if ($tf.Count -gt 1) {
        $t0 = $tf[0][0]; $j = 0
        $fcStep = @(for ($i = 0; $i -lt $tf.Count; $i++) {
            while ($tf[$i][0] - $tf[$j][0] -gt 10) { $j++ }
            $dt = $tf[$i][0] - $tf[$j][0]
            if ($tf[$i][0] - $t0 -ge 30 -and $dt -ge 9.5) { [math]::Round(($tf[$i][1] - $tf[$j][1]) * 10 / $dt) }
        })
    }
}
function Pct($a, $q) { if (-not $a.Count) { return $null }; $s = $a | Sort-Object; $s[[math]::Min($s.Count - 1, [int]([math]::Floor($q * $s.Count)))] }
$sum = [ordered]@{
    tag            = $Tag
    seconds        = $Secs
    exited_early   = [bool]$ExitedEarly   # true = the game quit (or crashed) before the time limit
    exit_code      = $ExitCode
    lines          = $lines.Count
    fail_hits      = $fails.Count
    fail_samples   = @($fails | Select-Object -First 8)
    warn_count     = $warn.Count
    warn_samples   = @($warn | Group-Object { $_ -replace '\d+', 'N' } | Sort-Object Count -Descending | Select-Object -First 6 | ForEach-Object { "x$($_.Count) $($_.Group[0])" })
    error_count    = $err.Count
    error_samples  = @($err | Select-Object -First 6)
    fps_samples    = $fps.Count
    fps_avg        = $(if ($fps.Count) { [math]::Round(($fps | Measure-Object -Average).Average, 1) } else { $null })
    fps_p05        = Pct $fps 0.05
    worst_ms_p95   = Pct $worst 0.95
    worst_ms_max   = $(if ($worst.Count) { ($worst | Measure-Object -Maximum).Maximum } else { $null })
    warmup_worst_ms = $warmWorst   # worst frame in the first samples (loading / race-start hitch)
    frames_total   = $(if ($fc.Count) { $fc[-1] } else { $null })
    frames_per_10s_min = $(if ($fcStep.Count) { ($fcStep | Measure-Object -Minimum).Minimum } else { $null })
    last_lines     = @($lines | Select-Object -Last 5)
}
$json = $sum | ConvertTo-Json -Depth 4
if ($Out) { Set-Content (Join-Path $Out "$Tag.summary.json") $json -Encoding utf8 }
$json
