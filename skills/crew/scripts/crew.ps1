# How many helpers fit into the plan limits (rules in ../SKILL.md). Remembers every check in ~/.factory/crew/<project>.csv.
# It only suggests: the lead decides.
param(
    [Parameter(Mandatory)][double]$Used5h, [Parameter(Mandatory)][double]$Left5hMins,
    [Parameter(Mandatory)][double]$UsedWeek, [Parameter(Mandatory)][double]$LeftWeekHours,
    [Parameter(Mandatory)][int]$Workers, [int]$Most = 4, [string]$Project = "default",
    [string]$StateDir = (Join-Path $HOME ".factory\crew"), [long]$Now = 0
)
$ErrorActionPreference = "Stop"
$inv = [Globalization.CultureInfo]::InvariantCulture
$Aim = 95      # where the 5 hours may lead with one more helper
$Over = 99     # from here on it is too much
$Stop = 97     # everybody stops here, with notes: the rest is for the lead, who picks up after the reset (the user, 2026-12-19)
$StopWeek = 95
$Start = 4     # percent a new helper needs to read itself in
New-Item -ItemType Directory -Force $StateDir | Out-Null
$file = Join-Path $StateDir "$($Project -replace '[^\w-]', '_').csv"
if (-not $Now) { $Now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() }
$old = @(if (Test-Path $file) { Import-Csv $file | ForEach-Object {
    [pscustomobject]@{ t = [long]$_.time; h = [double]::Parse($_.used5h, $inv); w = [double]::Parse($_.usedweek, $inv); n = [int]$_.workers; say = $_.say } } })
# A promotion is a dated exception (~/.factory/crew/promo.json, fields in ../SKILL.md): it counts between its dates only and
# ends by itself. Usage counts differently on both sides of a date, so readings from the other side say nothing about the pace.
$promo = $null; $promoSays = @(); $all = $old; $resetWaits = $false; $realWeek = $LeftWeekHours
$promoFile = Join-Path $StateDir "promo.json"
if (Test-Path $promoFile) {
    $p = Get-Content $promoFile -Raw | ConvertFrom-Json
    $unix = { param($d) if ($d) { ([DateTimeOffset]$d).ToUnixTimeSeconds() } else { 0 } }
    $day = { param($t) [DateTimeOffset]::FromUnixTimeSeconds($t).ToLocalTime().ToString("ddd MM-dd HH:mm", $inv) }
    $begins = & $unix $p.starts; $ends = & $unix $p.ends; $resetBy = & $unix $p.reset_by; $resetPlan = & $unix $p.reset_plan
    if ($Now -ge $ends) { $old = @($old | Where-Object { $_.t -ge $ends }); $promoSays += "PROMO over ($($p.name)): normal pace again" }
    elseif ($Now -ge $begins) {
        $promo = $p; $old = @($old | Where-Object { $_.t -ge $begins })
        if ($p.most -and -not $PSBoundParameters.ContainsKey("Most")) { $Most = [int]$p.most }
        $promoSays += "PROMO EXCEPTION until $(& $day $ends): $($p.name); up to $Most helpers"
        # the one reset by hand ends the week early. Used already? Then the week fell between two readings.
        $w = @(@($old | ForEach-Object { $_.w }) + $UsedWeek); $gone = [bool]$p.reset_used
        for ($i = 1; $i -lt $w.Count; $i++) { if ($w[$i] -lt $w[$i - 1] - 3) { $gone = $true } }
        if ($gone) { $promoSays += "  the reset by hand is used: the week runs to its normal end" }
        elseif ($resetBy -and $Now -lt $resetBy) {
            $resetWaits = $true   # it can be pressed any day until then, so a week that runs dry early is no reason to go slow
            $aimAt = if ($Now -lt $resetPlan) { $resetPlan } else { $resetBy }
            $LeftWeekHours = [math]::Min($LeftWeekHours, ($aimAt - $Now) / 3600)
            $promoSays += "  the week ends early, at the reset by hand: spend it by then, sooner is fine ($([math]::Round((95 - $UsedWeek) / [math]::Max(1, $LeftWeekHours), 1).ToString($inv)) points of the week an hour)"
            if ($UsedWeek -ge 90 -or $Now -ge $resetPlan) { $promoSays += "  ASK THE USER NOW to press the reset ($($p.reset_where)) (also to their phone: at 100 % you can no longer write to them), last chance $(& $day $resetBy)" }
        }
    }
}
$rows = @($old) + [pscustomobject]@{ t = $Now; h = $Used5h; w = $UsedWeek; n = $Workers; say = "" }
$last = $rows.Count - 1

# The 5 hours, looked at over about 10, 30 and 90 minutes. Counted per head (helpers + the lead), so that readings with
# another number of helpers still count. A reading belongs to the stretch before it.
$first = $last; while ($first -gt 0 -and $rows[$first - 1].h -le $rows[$first].h -and $Now - $rows[$first - 1].t -le 18000) { $first-- }
$looks = @()
foreach ($l in @(@(10, 1), @(30, 2), @(90, 1))) {
    $from = $null
    for ($i = $first; $i -lt $last; $i++) { $age = ($Now - $rows[$i].t) / 60; if ($age -ge 5 -and $age -le $l[0] * 1.5) { $from = $i; break } }
    if ($null -eq $from -or ($looks | Where-Object { $_.from -eq $from })) { continue }
    $heads = 0.0; for ($i = $from + 1; $i -le $last; $i++) { $heads += ($rows[$i].n + 1) * ($rows[$i].t - $rows[$i - 1].t) / 3600 }
    # whole percents: the difference of two readings can be off by nearly one
    $looks += [pscustomobject]@{ from = $from; mins = ($Now - $rows[$from].t) / 60; per = ($Used5h - $rows[$from].h) / $heads; off = 0.7 / $heads; weight = $l[1] }
}
$hours = $Left5hMins / 60
function Get-End([double]$per, [int]$n) { $Used5h + $per * ($n + 1) * $hours }
$mid = $null
if ($looks) {
    $sum = ($looks | Measure-Object weight -Sum).Sum
    $per = 0.0; foreach ($l in $looks) { $per += $l.per * $l.weight / $sum }
    # how unsure: how much the three disagree, and the rounding of the longest
    $var = 0.0; foreach ($l in $looks) { $var += [math]::Pow($l.per - $per, 2) * $l.weight / $sum }
    # (under half an hour there is nothing to compare with, and helpers cost most at their start: 30 % more doubt)
    $young = if ($looks[-1].mins -lt 25) { 0.3 * $per } else { 0 }
    $off = [math]::Sqrt($var + [math]::Pow($looks[-1].off, 2) + $young * $young)
    $low = Get-End ([math]::Max(0, $per - $off)) $Workers; $mid = Get-End $per $Workers; $high = Get-End ($per + $off) $Workers
}
# The week: by the clock, nights and all; it moves in whole percents, so never over less than two and a half hours.
$at = $old | Where-Object { $a = ($Now - $_.t) / 60; $a -ge 150 -and $a -le 1440 -and $_.w -le $UsedWeek } | Select-Object -First 1
# Before that: both limits count the same work, so what the 5 hours took tells what the week takes (about 1 for every 7).
$d5 = 0.0; $dw = 0.0; for ($i = 1; $i -le $last; $i++) { if ($rows[$i].h -ge $rows[$i - 1].h -and $rows[$i].w -ge $rows[$i - 1].w) { $d5 += $rows[$i].h - $rows[$i - 1].h; $dw += $rows[$i].w - $rows[$i - 1].w } }
$share = if ($d5 -ge 60) { $dw / $d5 } else { ($dw + 60 / 7) / ($d5 + 60) }
$week = if ($at) { $UsedWeek + ($UsedWeek - $at.w) / (($Now - $at.t) / 3600) * $LeftWeekHours } elseif ($null -ne $mid) { $UsedWeek + $per * ($Workers + 1) * $share * $LeftWeekHours } else { $null }
# how many hours of work at this pace the week still holds, and how many heads could go on until it resets
$weekHours = if ($null -ne $mid -and $per -gt 0) { (95 - $UsedWeek) / ($per * ($Workers + 1) * $share) } else { $null }
$weekHeads = if ($null -ne $weekHours -and $LeftWeekHours -gt 0) { $weekHours / $LeftWeekHours * ($Workers + 1) } else { $null }

$fit = $Workers
if ($null -ne $mid -and $per -gt 0 -and $hours -gt 0) { $fit = [math]::Floor(($Aim - $Used5h) / ($per * $hours) - 1 + 0.1) }
$fit = [math]::Max(1, [math]::Min($Most, $fit))
$before = if ($old) { $old[-1] } else { $null }
$again = $before -and $before.n -eq $Workers -and $before.say -match "^(WATCH|DROP)" -and $Now - $before.t -le 2400

if ($Used5h -ge $Stop -or $UsedWeek -ge $StopWeek) { $say = "STOP ALL"; $why = "the rest is for picking up after the reset: everybody on hold, wake-up timers set, then the lead goes quiet too" }
elseif ($Workers -eq 0) { $say = "ADD"; $why = "what is left at the reset is lost: never nobody" }
elseif ($null -eq $mid) { $say = if ($Workers -lt 3 -and $Used5h -lt 60) { "ADD" } else { "KEEP" }; $why = "pace not known yet, check again in 5 to 10 minutes" }
elseif ($mid -gt $Over -and $fit -lt $Workers) {
    if ($low -gt $Over) { $say = "DROP to $fit"; $why = "too much even at the low end" }
    elseif ($again) { $say = "DROP to $fit"; $why = "too much for the second time in a row" }
    else { $say = "WATCH"; $why = "maybe too much, not sure: check again in 5 to 10 minutes" }
}
elseif ($Workers -lt $Most -and (Get-End $per ($Workers + 1)) + $Start -le $Aim -and $high -le 100) { $say = "ADD"; $why = "room would go unused" }
else { $say = "KEEP"; $why = "on track" }

# the tighter limit decides: nobody new while the week would run dry before its reset
if ($null -ne $weekHours -and $weekHours -lt $LeftWeekHours -and -not $resetWaits) {
    if ($say -eq "ADD" -and $Workers -ge 1) { $say = "KEEP"; $why = "the 5 hours have room, the week has not" }
    elseif ($Workers -gt 1) { $why += "; but the week runs dry first" }
}

if (-not $all) { "time,used5h,usedweek,workers,say" | Set-Content $file -Encoding ascii }
[string]::Format($inv, "{0},{1},{2},{3},{4}", $Now, $Used5h, $UsedWeek, $Workers, $say) | Add-Content $file -Encoding ascii
# look again at half the time left until the stop, between 3 and 15 minutes; the pulse reads this
$next = 15; if ($null -ne $mid -and $per -gt 0) { $next = [math]::Max(3, [math]::Min(15, [math]::Floor(($Stop - $Used5h) / ($per * ($Workers + 1)) * 30))) }
if ($say -eq "WATCH") { $next = [math]::Min($next, 8) }
Set-Content (Join-Path $StateDir "$($Project -replace '[^\w-]', '_')-every-limits.txt") $next -Encoding ascii
$promoSays
"suggests $say  workers=$Workers  $why; look again in $next min"
if ($null -eq $mid) { "5 hours: $Used5h % now, reset in $([math]::Round($Left5hMins)) min, not enough readings" }
else {
    "5 hours: $Used5h % now, reset in $([math]::Round($Left5hMins)) min: likely $([math]::Round($mid)) % (between $([math]::Round($low)) and $([math]::Round($high)))"
    "  by lookback: " + (($looks | ForEach-Object { "$([math]::Round($_.mins)) min -> $([math]::Round((Get-End $_.per $Workers))) %" }) -join ", ")
    "  with helpers: " + ((1..$Most | ForEach-Object { "$_ -> $([math]::Round((Get-End $per $_))) %" }) -join ", ")
}
# The goal, said at every check: the 5 hours end near $Aim %. Well below that is waste, and then the reason has to be named.
if ($null -ne $mid -and $Used5h -lt $Stop) {
    $short = [math]::Round($Aim - $mid)
    if ($short -le 10) { "goal:    $Aim % at the reset: on pace" }
    else {
        "goal:    $Aim % at the reset: BEHIND by about $short points, that is waste. Find out what holds it back and change it:"
        $jobs = $null; $turnDir = $env:FACTORY_TURN_DIR; if (-not $turnDir) { $turnDir = Join-Path $HOME ".factory\turns" }
        try { $jobs = Get-Content (Join-Path $turnDir "state.json") -Raw -ErrorAction Stop | ConvertFrom-Json } catch {}
        $wait = @(if ($jobs) { $jobs.waiters | Where-Object { $_ } }); $long = 0
        foreach ($x in $wait) { $long = [math]::Max($long, ($Now - $x.since) / 60) }
        $why = @()
        if ($jobs -and $jobs.paused) { $why += "PC PAUSED (the user plays): plans, judges, reviews, texts still fit" }
        elseif ($wait.Count -ge 3 -or $long -gt 10) { $why += "PC FULL: $($wait.Count) builds or test games wait, the longest for $([math]::Round($long)) min. Add helpers whose work needs no build (plans, judges, reviews, texts), and look at why jobs take so long" }
        if ($Workers -ge $Most) { $why += "HELPER LIMIT: $Workers of $Most run. The lead may go over it with -Most while the PC keeps up" }
        if ($null -ne $weekHours -and $weekHours -lt $LeftWeekHours -and -not $resetWaits) { $why += "WEEK: it would run dry before its reset, so slower is right" }
        if (-not $why) { $why += "TOO FEW HELPERS: nothing else is in the way, start the next ready task now" }
        $why | ForEach-Object { "  - $_" }
        "  Nothing ready to start? Then say that to the user, with this number."
    }
}
# A reset by hand that is still unused: the calculation is another one. There are TWO budgets until the week's normal reset, what
# is left of this week and a whole fresh one, and the first is lost if it is not used up by the reset's last day.
if ($resetWaits -and $null -ne $mid -and $per -gt 0) {
    $at = { param($h) [DateTimeOffset]::FromUnixTimeSeconds($Now + [long]($h * 3600)).ToLocalTime().ToString("ddd MM-dd HH:mm", $inv) }
    $one = [math]::Max(0, 95 - $UsedWeek); $two = 95; $toLast = ($resetBy - $Now) / 3600
    $pace = $per * ($Workers + 1) * $share          # points of the week an hour, now
    $fullPace = $Aim / 5 * $share                   # the same with every 5-hour window at the goal
    $window = { param($p) [math]::Round([math]::Min(999, $p / $share * 5)) }
    "reset by hand: UNUSED. It never starts by itself, not even at 100 %: only the user can press it ($($promo.reset_where)), last chance $(& $at $toLast)"
    "  budget: $one points of this week + $two of a fresh one = $($one + $two) until the normal reset at $(& $at $realWeek)"
    foreach ($x in @(@("at this pace", $pace), @("at $Aim % of every window", $fullPace))) {
        $a = $one / $x[1]
        $press = [math]::Min($a, $toLast); $lost = [math]::Round([math]::Max(0, $one - $x[1] * $toLast)); $b = $press + $two / $x[1]
        "  $($x[0]): press it about $(& $at $press)$(if ($lost) { ", $lost points LOST" }), then " + $(if ($b -lt $realWeek) { "the fresh week is empty about $(& $at $b): $([math]::Round($realWeek - $b)) h standing still" } else { "$([math]::Round([math]::Max(0, $two - $x[1] * ($realWeek - $press)))) points of the fresh week are left over" })
    }
    "  to lose nothing: at least $(& $window ($one / $toLast)) % of each window until the last chance; spread evenly to the normal reset: $(& $window (($one + $two) / $realWeek)) %"
    "  best moment: the week nearly empty AND the 5 hours nearly full, it clears both"
}
if ($null -eq $weekHours) { "week:    $UsedWeek % now, reset in $([math]::Round($LeftWeekHours)) h" }
else { "week:    $UsedWeek % now, reset in $([math]::Round($LeftWeekHours)) h: at this pace it lasts about $([math]::Round($weekHours)) h of work; around the clock it carries about $([math]::Round([math]::Max(0, $weekHeads - 1), 1)) helpers beside the lead" }
# Which limit comes first, by the clock. One window of 5 hours takes $full % of the week.
if ($null -ne $weekHours) {
    $rate = $per * ($Workers + 1)
    $clock = { param($h) [DateTimeOffset]::FromUnixTimeSeconds($Now + [long]($h * 3600)).ToLocalTime().ToString("ddd HH:mm", $inv) }
    $hit5 = ($Stop - $Used5h) / $rate; $five = $hit5 -lt $hours
    "5 hours: " + $(if ($five) { "full at $(& $clock $hit5), BEFORE its reset at $(& $clock $hours)" } else { "reset at $(& $clock $hours) comes first" })
    # the week moves in whole percents: one more or less changes the answer
    $a = [math]::Max(0, ($StopWeek - $UsedWeek - 1)) / ($rate * $share); $b = ($StopWeek - $UsedWeek + 1) / ($rate * $share)
    "week:    " + $(if ($weekHours -lt $LeftWeekHours) { "full about $(& $clock $weekHours) (between $(& $clock $a) and $(& $clock $b)), BEFORE its reset at $(& $clock $LeftWeekHours)" } else { "reset at $(& $clock $LeftWeekHours) comes first" })
    $full = 100 * $share
    $budget = [math]::Max(0, $StopWeek - $UsedWeek) / $share / [math]::Max(1, $LeftWeekHours / 5)
    "budget:  a full 5-hour window takes about $([math]::Round($full)) % of the week; to last until the reset, $([math]::Round([math]::Min(100, $budget))) % of each window"
}
