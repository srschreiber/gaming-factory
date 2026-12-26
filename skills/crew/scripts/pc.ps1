# pc.ps1 [-Secs 20]: what this PC is, and how busy it is RIGHT NOW. Run it before saying that the PC is (or is not) the bottleneck, before
# deciding how many helpers fit, and once at the start of a session: the user may sit at another machine (a laptop) today.
# Writes the hardware to ~/.factory/crew/hardware.json; says when it differs from last time.
param([int]$Secs = 20)
$ErrorActionPreference = "SilentlyContinue"
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1; $os = Get-CimInstance Win32_OperatingSystem
$gpu = @(Get-CimInstance Win32_VideoController | ForEach-Object Name | Where-Object { $_ -notmatch 'Basic|Virtual|Remote' })
$hw = [ordered]@{ pc = $env:COMPUTERNAME; laptop = [bool](Get-CimInstance Win32_Battery); cpu = $cpu.Name.Trim(); cores = $cpu.NumberOfCores; threads = $cpu.NumberOfLogicalProcessors
    gpu = $gpu; ram_gb = [math]::Round($os.TotalVisibleMemorySize / 1MB); disk = @(Get-PhysicalDisk | ForEach-Object { "$($_.FriendlyName) $($_.MediaType)" }) }
$file = Join-Path $HOME ".factory\crew\hardware.json"; $new = $hw | ConvertTo-Json -Compress
$old = if (Test-Path $file) { (Get-Content $file -Raw).Trim() } else { "" }
if ($old -and $old -ne $new) { "OTHER HARDWARE than last time: think anew about how many helpers, builds and games fit" }
Set-Content $file $new -Encoding ascii
"$($hw.pc): $($hw.cpu), $($hw.cores) cores / $($hw.threads) threads; $($gpu -join ' + '); $($hw.ram_gb) GB RAM; $(if ($hw.laptop) { 'LAPTOP (battery)' } else { 'desktop' })"
$n = [math]::Max(2, [int]($Secs / 2)); $c = @(); $d = @()
foreach ($i in 1..$n) { $s = (Get-Counter '\Processor(_Total)\% Processor Time', '\PhysicalDisk(_Total)\% Disk Time' -SampleInterval 2).CounterSamples; $c += $s[0].CookedValue; $d += $s[1].CookedValue }
$mean = ($c | Measure-Object -Average).Average; $free = [math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB, 1)
"now, over $($n * 2) s: CPU {0:n0} % (min {1:n0}, max {2:n0}), disk {3:n0} %, RAM free $free GB" -f $mean, ($c | Measure-Object -Minimum).Minimum, ($c | Measure-Object -Maximum).Maximum, ($d | Measure-Object -Average).Average
if ($mean -ge 85) { "verdict: the CPU is full" } elseif ($free -lt 4) { "verdict: the memory is full" } elseif (($d | Measure-Object -Average).Average -ge 80) { "verdict: the disk is full" }
else { "verdict: the PC has room. If jobs wait, our own queue rules are the bottleneck, not the PC" }
