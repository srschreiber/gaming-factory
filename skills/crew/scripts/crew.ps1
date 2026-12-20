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
# the pace of another crew says nothing about this one: look back to the last check with another number of helpers
$since = 0
for ($i = $old.Count - 1; $i -ge 0; $i--) { if ([int]$old[$i].workers -ne $Workers) { $since = $i; break } }
$crew = @($old | Select-Object -Skip $since)

# percent per hour since an earlier check of the same window, so many minutes ago; $null when there is none. The limits
# come in whole percent: over a short time one step of the weekly one would look like a flood, so that looks back further.
function Get-Rate([string]$col, [double]$used, [int]$from, [int]$to) {
    $at = $(if ($col -eq "used5h") { $crew } else { $old }) | Where-Object { $age = $now - [long]$_.time; $age -ge $from * 60 -and $age -le $to * 60 -and [double]::Parse($_.$col, $inv) -le $used } | Select-Object -First 1
    if ($at) { ($used - [double]::Parse($at.$col, $inv)) / (($now - [long]$at.time) / 3600) }
}
function Get-End([double]$used, $rate, [double]$hours) { if ($null -eq $rate) { $null } else { $used + $rate * $hours } }

$end5 = Get-End $Used5h (Get-Rate "used5h" $Used5h 5 40) ($Left5hMins / 60)
$endW = Get-End $UsedWeek (Get-Rate "usedweek" $UsedWeek 150 1440) $LeftWeekHours
$show = { param($e) if ($null -eq $e) { "not known yet" } else { "$([math]::Round($e)) %" } }
# Only the pace decides (the user, 2026-12-19): 70 % used with four helpers is fine when it leads to 95 % at the reset.
# $Aim is where it may lead; a new helper first reads for about $Start percent of the 5 hours.
$Aim = 95; $Start = 4
function Get-Fit([double]$used, $end) { if ($null -eq $end -or $end -le $used) { $Most } else { [math]::Floor($Workers * ($Aim - $used) / ($end - $used) + 0.05) } }
$fit = [math]::Max(1, [math]::Min($Most, [math]::Min((Get-Fit $Used5h $end5), (Get-Fit $UsedWeek $endW))))
$each = if ($null -ne $end5 -and $Workers) { ($end5 - $Used5h) / $Workers } else { $null }

if ($Workers -eq 0) { $say = "ADD"; $why = "what is left at the reset is lost: never nobody" }
elseif ($null -eq $end5) { $say = if ($Workers -lt 3 -and $Used5h -lt 60) { "ADD" } else { "KEEP" }; $why = "pace not known yet, check again in 5 to 10 minutes" }
elseif ($fit -lt $Workers -and ($end5 -gt 99 -or $endW -gt 99)) { $say = "DROP to $fit"; $why = "at this pace the limit is hit before it resets" }
elseif ($Workers -lt $Most -and $fit -gt $Workers -and $end5 + $each + $Start -le $Aim) { $say = "ADD"; $why = "room would go unused" }
else { $say = "KEEP"; $why = "on track" }

if (-not $old) { "time,used5h,usedweek,workers,say" | Set-Content $file -Encoding ascii }
[string]::Format($inv, "{0},{1},{2},{3},{4}", $now, $Used5h, $UsedWeek, $Workers, $say) | Add-Content $file -Encoding ascii
# the limits come in whole percent, so a short look back says little: show how far off the forecast can be
$seen = @($crew | Where-Object { $a = $now - [long]$_.time; $a -ge 300 -and $a -le 2400 }) | Select-Object -First 1
$range = if ($seen -and $null -ne $end5) { $off = $Left5hMins * 60 / ($now - [long]$seen.time); "  (between $([math]::Round([math]::Max($Used5h, $end5 - $off))) and $([math]::Round($end5 + $off)) %, from $([math]::Round(($now - [long]$seen.time) / 60)) min of looking)" }
"suggests $say  workers=$Workers  $why"
"5 hours: $Used5h % now, $(& $show $end5) at the reset in $([math]::Round($Left5hMins)) min$range"
"week:    $UsedWeek % now, $(& $show $endW) at the reset in $([math]::Round($LeftWeekHours)) h"
