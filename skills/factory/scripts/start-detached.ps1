# Start a long factory job (an evidence driver, a build+runs pipeline) as a detached, hidden, BelowNormal process,
# so it survives tool-call and background-shell timeouts. Writes <Out>\driver.pid and <Out>\driver.log.
# The job script should append "===== <step> <time>" lines to <Out>\progress.txt and finish with "===== DONE".
#
#   start-detached.ps1 -Script C:\path\driver.ps1 -Out C:\runs\x [-Args "-Foo","bar"]
#   start-detached.ps1 -Out C:\runs\x -Status            # prints pid state and the last progress lines
param(
    [Parameter(Mandatory)][string]$Out,
    [string]$Script,
    [string[]]$Args = @(),
    [switch]$Status
)
$ErrorActionPreference = "Stop"
New-Item -ItemType Directory -Force $Out | Out-Null
$pidFile = Join-Path $Out "driver.pid"
$progress = Join-Path $Out "progress.txt"

if ($Status) {
    $alive = $false
    if (Test-Path $pidFile) { $p = Get-Process -Id ([int](Get-Content $pidFile)) -ErrorAction SilentlyContinue; $alive = [bool]$p }
    "running: $alive"
    if (Test-Path $progress) { Get-Content $progress -Tail 5 }
    return
}
if (-not $Script) { throw "-Script is required (or use -Status)" }
$shell = (Get-Command pwsh -ErrorAction SilentlyContinue).Source
if (-not $shell) { $shell = (Get-Command powershell).Source }
$argList = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$Script`"") + $Args
$p = Start-Process $shell -ArgumentList $argList -WindowStyle Hidden -PassThru `
    -RedirectStandardOutput (Join-Path $Out "driver.log") -RedirectStandardError (Join-Path $Out "driver.err.log")
try { $p.PriorityClass = "BelowNormal" } catch {}
Set-Content $pidFile $p.Id
"started pid $($p.Id); progress: $progress"
