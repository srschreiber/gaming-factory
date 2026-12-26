# no-starving.ps1 [-AfterMin 12]: a build the queue started at idle priority beside games gets BelowNormal once it runs that long; at idle it
# starved for 72 minutes on a full PC (2026-12-25: 4 minutes of work in 37). Only cargo, rustc, clippy, link with a build of the queue
# as ancestor; nothing while the queue is paused (somebody plays).
param([int]$AfterMin = 12)
$state = Get-Content "$HOME\.factory\turns\state.json" -Raw | ConvertFrom-Json
if ($state.paused) { return }
$all = Get-CimInstance Win32_Process; $by = @{}; $all | ForEach-Object { $by[[int]$_.ProcessId] = $_ }
foreach ($p in $all | Where-Object { $_.Name -match '^(cargo|cargo-clippy|clippy-driver|rustc|link|lld-link|rust-lld)\.exe$' }) {
    $top = $p; $n = 0
    while ($by.ContainsKey([int]$top.ParentProcessId) -and $by[[int]$top.ParentProcessId].Name -match '^cargo' -and $n++ -lt 12) { $top = $by[[int]$top.ParentProcessId] }
    if (((Get-Date) - $top.CreationDate).TotalMinutes -lt $AfterMin) { continue }
    $q = Get-Process -Id $p.ProcessId -ErrorAction SilentlyContinue
    if ($q -and $q.PriorityClass -eq 'Idle') { try { $q.PriorityClass = 'BelowNormal'; "$(Get-Date -Format HH:mm:ss) raised $($p.Name) $($p.ProcessId)" } catch {} }
}
