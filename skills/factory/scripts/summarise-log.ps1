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
$worst = @(foreach ($l in $lines) { if ($l -match $WorstRegex) { [double]$matches[1] } })
$worst = @($worst | Select-Object -Skip $SkipSamples)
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
    last_lines     = @($lines | Select-Object -Last 5)
}
$json = $sum | ConvertTo-Json -Depth 4
if ($Out) { Set-Content (Join-Path $Out "$Tag.summary.json") $json -Encoding utf8 }
$json
