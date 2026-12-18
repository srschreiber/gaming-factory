# Game Factory: run a build command, count warnings/errors, write <Out>\build.json.
#
#   build-check.ps1 -Cmd "cargo build" -Dir <worktree> -Out <dir> [-Env "CARGO_TARGET_DIR=..."]
#                   [-WarningRegex '^warning'] [-ErrorRegex '^error'] [-Baseline <old build.json>]
#
# With -Baseline, "new_warnings" lists warnings that weren't in the baseline (line numbers stripped,
# so moved code doesn't count as new). The standard is: exit 0, zero errors, zero new warnings.
# Waits for its turn first (turn-lib.ps1): up to 2 builds at a time, never beside a game run. "seconds" excludes the wait.
param(
    [Parameter(Mandatory)][string]$Cmd,
    [Parameter(Mandatory)][string]$Dir,
    [Parameter(Mandatory)][string]$Out,
    [string[]]$Env = @(),
    [string]$WarningRegex = '^warning(\[|:)',
    [string]$ErrorRegex = '^error(\[|:)',
    [string]$Tag = "build",
    [string]$Baseline,
    [int]$TurnWaitMins = 120
)
New-Item -ItemType Directory -Force $Out | Out-Null
foreach ($kv in $Env) { $k, $v = $kv -split '=', 2; [Environment]::SetEnvironmentVariable($k, $v, "Process") }
$log = Join-Path $Out "$Tag.log.txt"
. (Join-Path $PSScriptRoot "turn-lib.ps1")
$ErrorActionPreference = "Stop"
$turn = Enter-Turn -Kind build -Label "$(Split-Path $Dir -Leaf) $Tag" -MaxWaitMins $TurnWaitMins
$ErrorActionPreference = "Continue"
Push-Location $Dir
try {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    # cmd /c so stderr is plain text, not PowerShell error records
    cmd /c "$Cmd 2>&1" | Tee-Object -FilePath $log | Out-Null
    $code = $LASTEXITCODE
    $sw.Stop()
} finally { Pop-Location; Exit-Turn $turn }
$lines = @(Get-Content $log)
# a warning "key" = the warning line + the following location line, minus line/col numbers
$keys = for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match $WarningRegex -and $lines[$i] -notmatch 'generated \d+ warning') {
        $loc = if ($i + 1 -lt $lines.Count) { $lines[$i + 1] -replace ':\d+:\d+', '' } else { "" }
        "$($lines[$i]) @ $($loc.Trim())"
    }
}
$keys = @($keys)
$errs = @($lines | Where-Object { $_ -match $ErrorRegex })
$new = @()
if ($Baseline -and (Test-Path $Baseline)) {
    $old = (Get-Content $Baseline -Raw | ConvertFrom-Json).warnings
    $new = @($keys | Where-Object { $old -notcontains $_ })
}
$res = [ordered]@{ cmd = $Cmd; exit_code = $code; seconds = [int]$sw.Elapsed.TotalSeconds; error_count = $errs.Count; errors = @($errs | Select-Object -First 10)
    warning_count = $keys.Count; warnings = $keys; new_warnings = $new; baseline = $Baseline
    pass = ($code -eq 0 -and $errs.Count -eq 0 -and $new.Count -eq 0) }
$json = $res | ConvertTo-Json -Depth 4
Set-Content (Join-Path $Out "$Tag.json") $json -Encoding utf8
$json
