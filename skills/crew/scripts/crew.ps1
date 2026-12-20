# How many helpers fit into the plan limits (rules in ../SKILL.md). Remembers every check in ~/.factory/crew/<project>.csv.
param(
    [Parameter(Mandatory)][double]$Used5h, [Parameter(Mandatory)][double]$Left5hMins,
    [Parameter(Mandatory)][double]$UsedWeek, [Parameter(Mandatory)][double]$LeftWeekHours,
    [Parameter(Mandatory)][int]$Workers, [int]$Most = 4, [string]$Project = "default",
    [string]$StateDir = (Join-Path $HOME ".factory\crew")
)
$ErrorActionPreference = "Stop"
$inv = [Globalization.CultureInfo]::InvariantCulture
New-Item -ItemType Directory -Force $StateDir | Out-Null
$file = Join-Path $StateDir "$($Project -replace '[^\w-]', '_').csv"
$now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$old = @(if (Test-Path $file) { Import-Csv $file })

# percent per hour since an earlier check of the same window, so many minutes ago; $null when there is none. The limits
# come in whole percent: over a short time one step of the weekly one would look like a flood, so that looks back further.
function Get-Rate([string]$col, [double]$used, [int]$from, [int]$to) {
    $at = $old | Where-Object { $age = $now - [long]$_.time; $age -ge $from * 60 -and $age -le $to * 60 -and [double]::Parse($_.$col, $inv) -le $used } | Select-Object -First 1
    if ($at) { ($used - [double]::Parse($at.$col, $inv)) / (($now - [long]$at.time) / 3600) }
}
function Get-End([double]$used, $rate, [double]$hours) { if ($null -eq $rate) { $null } else { $used + $rate * $hours } }

$end5 = Get-End $Used5h (Get-Rate "used5h" $Used5h 5 120) ($Left5hMins / 60)
$endW = Get-End $UsedWeek (Get-Rate "usedweek" $UsedWeek 150 1440) $LeftWeekHours
$show = { param($e) if ($null -eq $e) { "not known yet" } else { "$([math]::Round($e)) %" } }
$worst = @($end5, $endW) | Where-Object { $null -ne $_ } | Sort-Object -Descending | Select-Object -First 1

# aim: 85 to 90 % used when a window resets (the user, 2026-12-19)
# and the nearer a limit, the fewer helpers, whatever the pace: each one can still surprise
$cap = if ($Used5h -ge 75 -or $UsedWeek -ge 82) { 1 } elseif ($Used5h -ge 60 -or $UsedWeek -ge 75) { 2 } elseif ($Used5h -ge 45) { 3 } else { $Most }
$Most = [math]::Min($Most, $cap)
# but never nobody: what is left at the reset is lost, so one works on until the limit stops it (the user, 2026-12-19)
if (($Used5h -ge 88 -or $UsedWeek -ge 90) -and $Workers -le 1) { $say = if ($Workers) { "KEEP" } else { "ADD" }; $why = "one works on to the very limit: save often, set the timer for the reset" }
elseif ($null -ne $worst -and $worst -gt 90) { $say = if ($Workers -gt 1) { "DROP" } else { "KEEP" }; $why = "at this pace more than 90 % is used at the reset" }
elseif ($Workers -gt $Most) { $say = "DROP"; $why = "so near a limit at most $Most" }
elseif ($Workers -ge $Most) { $say = "KEEP"; $why = "$Most is the most" }
elseif ($null -eq $end5) { $say = if ($Workers -lt 3) { "ADD" } else { "KEEP" }; $why = "pace not known yet, check again in 5 to 10 minutes" }
elseif ($worst -lt 75) { $say = "ADD"; $why = "room would go unused" }
else { $say = "KEEP"; $why = "on track" }

if (-not $old) { "time,used5h,usedweek,workers,say" | Set-Content $file -Encoding ascii }
[string]::Format($inv, "{0},{1},{2},{3},{4}", $now, $Used5h, $UsedWeek, $Workers, $say) | Add-Content $file -Encoding ascii
"$say  workers=$Workers  $why"
"5 hours: $Used5h % now, $(& $show $end5) at the reset in $([math]::Round($Left5hMins)) min"
"week:    $UsedWeek % now, $(& $show $endW) at the reset in $([math]::Round($LeftWeekHours)) h"
