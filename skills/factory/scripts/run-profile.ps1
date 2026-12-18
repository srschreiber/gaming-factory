# Game Factory: run one named profile from a project's .factory/config.json.
#
#   run-profile.ps1 -Config <root>\.factory\config.json -Profile smoke|shots|perf|balance|net -Out <dir>
#                   [-Exe <path>] [-Wt <worktree>] [-Root <main checkout>] [-Extra "K=V",...] [-Secs n] [-Tag name]
#                   [-Alone "<why>"]   # needs the PC for itself; speed tests get that by themselves
#
# Expands {home} {root} {wt} {exe} {out} {skill}; merges run.base_env + profile env + -Extra; checks run.forbidden_env.
# "net" uses the config's net section (net-test.ps1). Profiles with "command" run that command (e.g. a balance tool).
# After a "shots"-style run, builds <Out>\<tag>_sheet.png with contact-sheet.ps1.
param(
    [Parameter(Mandatory)][string]$Config,
    [Parameter(Mandatory)][string]$Profile,
    [Parameter(Mandatory)][string]$Out,
    [string]$Exe,
    [string]$Wt,
    [string]$Root,
    [string[]]$Extra = @(),
    [int]$Secs = 0,
    [string]$Tag,
    [string]$Alone,
    [int]$TurnWaitMins = 120   # give up if it isn't our turn by then (turn-lib.ps1)
)
$ErrorActionPreference = "Stop"
$aloneBefore = $env:FACTORY_ALONE
if ($Alone) { $env:FACTORY_ALONE = $Alone }   # read by every Enter-Turn below, also in child scripts
try {
$cfg = Get-Content $Config -Raw | ConvertFrom-Json
$skill = Split-Path $PSScriptRoot
if (-not $Root) { $Root = Split-Path (Split-Path $Config) }
if (-not $Wt) { $Wt = $Root }
if (-not $Tag) { $Tag = $Profile }
New-Item -ItemType Directory -Force $Out | Out-Null
function X([string]$s) {
    $s = $s.Replace('{home}', $HOME.Replace('\', '/')).Replace('{skill}', $skill.Replace('\', '/'))
    $s = $s.Replace('{root}', $Root.Replace('\', '/')).Replace('{wt}', $Wt.Replace('\', '/')).Replace('{out}', $Out.Replace('\', '/'))
    if ($Exe) { $s = $s.Replace('{exe}', $Exe.Replace('\', '/')) }
    $s
}
if (-not $Exe) { $Exe = X $cfg.build.exe }
$Exe = X $Exe
$forbid = @($cfg.run.forbidden_env)

if ($Profile -eq "net") {
    $n = $cfg.net
    $hostEnv = @($n.host_env | ForEach-Object { X $_ }) + $Extra
    $clientEnv = @($n.client_env | ForEach-Object { X $_ }) + $Extra
    foreach ($kv in $hostEnv + $clientEnv) { if ($forbid -contains ($kv -split '=', 2)[0]) { throw "forbidden env: $kv" } }
    $s = if ($Secs) { $Secs } else { [int]$n.secs }
    & (Join-Path $PSScriptRoot "net-test.ps1") -Exe $Exe -Out $Out -Secs $s -HostEnv $hostEnv -ClientEnv $clientEnv `
        -Pair @($n.pairs) -MustSee @($n.must_see) -FailPattern @($n.fail_patterns) -WorkDir (X $cfg.run.workdir) -TurnWaitMins $TurnWaitMins
    return
}

$p = $cfg.run.profiles.$Profile
if (-not $p) { throw "no profile '$Profile' in $Config" }
if ($p.command) {
    $cmd = X $p.command
    "running: $cmd"
    # run from a script file: passing a quoted command line to powershell.exe -Command drops the quotes
    # around paths with spaces (Windows PowerShell 5.1 native argument passing)
    $tmp = Join-Path $Out "$Tag.command.ps1"
    Set-Content $tmp $cmd -Encoding utf8
    # project tools start the game themselves, so the whole command is one game turn
    . (Join-Path $PSScriptRoot "turn-lib.ps1")
    $turn = Enter-Turn -Kind game -Label "$(Split-Path $Wt -Leaf) $Tag" -MaxWaitMins $TurnWaitMins
    try {
        if (-not $turn.nested) { Wait-BuildsIdle 45 }
        powershell -NoProfile -ExecutionPolicy Bypass -File $tmp
        $code = $LASTEXITCODE
    } finally { Exit-Turn $turn }
    "{""profile"": ""$Profile"", ""exit_code"": $code}"
    return
}
$envs = @($cfg.run.base_env | ForEach-Object { X $_ }) + @($p.env | ForEach-Object { X $_ }) + $Extra
foreach ($kv in $envs) { if ($forbid -contains ($kv -split '=', 2)[0]) { throw "forbidden env: $kv" } }
$s = if ($Secs) { $Secs } else { [int]$p.secs }
$fail = @($cfg.run.fail_patterns)
$json = & (Join-Path $PSScriptRoot "run-game.ps1") -Exe $Exe -Out $Out -Secs $s -Env $envs -Tag $Tag -FailPattern $fail -WorkDir (X $cfg.run.workdir) -TurnWaitMins $TurnWaitMins
# re-summarise with the project's fps/worst regexes and flow markers
$sum = & (Join-Path $PSScriptRoot "summarise-log.ps1") -Logs (Join-Path $Out "$Tag.out.txt"), (Join-Path $Out "$Tag.err.txt") -Tag $Tag -Out $Out `
    -FailPattern $fail -Secs $s -FpsRegex $cfg.run.fps_regex -WorstRegex $cfg.run.worst_regex | ConvertFrom-Json
$log = @(Get-Content (Join-Path $Out "$Tag.out.txt"), (Join-Path $Out "$Tag.err.txt") -ErrorAction SilentlyContinue | ForEach-Object { [string]$_ })
$flow = @(foreach ($m in @($cfg.run.flow_markers)) { [ordered]@{ marker = $m; hits = @($log | Where-Object { $_ -match $m }).Count } })
$sum | Add-Member -NotePropertyName flow -NotePropertyValue $flow
$sum | Add-Member -NotePropertyName env -NotePropertyValue $envs
$sum | Add-Member -NotePropertyName turn -NotePropertyValue (Get-Content (Join-Path $Out "$Tag.turn.json") -Raw | ConvertFrom-Json)
$shotDir = $envs | Where-Object { $_ -match '_SHOTS=' } | ForEach-Object { ($_ -split '=', 2)[1] } | Select-Object -First 1
if ($shotDir -and (Test-Path $shotDir) -and (Get-ChildItem $shotDir -Filter *.png -ErrorAction SilentlyContinue)) {
    $sheet = Join-Path $Out "${Tag}_sheet.png"
    & (Join-Path $PSScriptRoot "contact-sheet.ps1") -Dir $shotDir -OutFile $sheet -Max 24 -Cols 6 | Out-Null
    $sum | Add-Member -NotePropertyName sheet -NotePropertyValue $sheet
}
$json = $sum | ConvertTo-Json -Depth 5
Set-Content (Join-Path $Out "$Tag.summary.json") $json -Encoding utf8
$json
} finally { $env:FACTORY_ALONE = $aloneBefore }
