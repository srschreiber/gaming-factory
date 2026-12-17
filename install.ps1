# Gaming Factory installer (Windows PowerShell 5.1+ / PowerShell 7).
#
#   .\install.ps1                            # install or update the skills + agents into ~/.claude
#   .\install.ps1 -Link                      # symlink instead of copy (edits in this repo go live; needs Developer Mode or admin)
#   .\install.ps1 -Project C:\code\mygame    # also put a starter .factory/config.json in that game (if it has none)
#   .\install.ps1 -Labels -Repo owner/name   # create/refresh the factory:* labels on a GitHub repo (needs gh auth)
#   .\install.ps1 -Uninstall                 # remove what this repo installs
#
# Installs skills/factory, skills/model-factory and agents/*.md. Replaced files are backed up to
# ~/.claude/backups/gaming-factory-<time>/ first. Other skills and agents are left alone.

param(
    [switch]$Link,
    [string]$Project,
    [switch]$Labels,
    [string]$Repo,
    [switch]$Uninstall
)
$ErrorActionPreference = "Stop"
$here = $PSScriptRoot
$claude = Join-Path $HOME ".claude"
$skills = Get-ChildItem (Join-Path $here "skills") -Directory
$agents = Get-ChildItem (Join-Path $here "agents") -Filter "*.md"
$backup = Join-Path $claude ("backups\gaming-factory-" + (Get-Date -Format "yyyyMMdd-HHmmss"))

function Save-Old($path) {
    if (-not (Test-Path $path)) { return }
    $item = Get-Item $path -Force
    if (-not $item.LinkType) {
        New-Item -ItemType Directory -Force $backup | Out-Null
        Copy-Item $path (Join-Path $backup $item.Name) -Recurse -Force
    }
    Remove-Item $path -Recurse -Force
}

if ($Uninstall) {
    foreach ($s in $skills) { $d = Join-Path $claude "skills\$($s.Name)"; if (Test-Path $d) { Save-Old $d; "removed skill $($s.Name)" } }
    foreach ($a in $agents) { $d = Join-Path $claude "agents\$($a.Name)"; if (Test-Path $d) { Save-Old $d; "removed agent $($a.Name)" } }
    if (Test-Path $backup) { "backup: $backup" }
    return
}

New-Item -ItemType Directory -Force (Join-Path $claude "skills"), (Join-Path $claude "agents") | Out-Null
# Copy a skill over the installed one file by file (a running factory job may hold a script open, so never delete the
# whole folder first), then remove files the source no longer has.
function Sync-Dir($src, $dst) {
    $busy = @()
    $isLink = (Test-Path $dst) -and (Get-Item $dst -Force).LinkType
    if ($isLink) { Remove-Item $dst -Force }
    if (Test-Path $dst) {
        New-Item -ItemType Directory -Force $backup | Out-Null
        Copy-Item $dst (Join-Path $backup (Split-Path $dst -Leaf)) -Recurse -Force
    }
    Get-ChildItem $src -Recurse -File | ForEach-Object {
        $to = Join-Path $dst $_.FullName.Substring($src.Length + 1)
        New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null
        try { Copy-Item $_.FullName $to -Force -ErrorAction Stop } catch { $busy += $to }
    }
    if (Test-Path $dst) {
        Get-ChildItem $dst -Recurse -File | Where-Object { -not (Test-Path (Join-Path $src $_.FullName.Substring($dst.Length + 1))) } |
            ForEach-Object { try { Remove-Item $_.FullName -Force -ErrorAction Stop } catch { $busy += $_.FullName } }
    }
    foreach ($b in $busy) { "WARNING: in use, not updated: $b (rerun install when factory jobs finish)" }
}
foreach ($s in $skills) {
    $dst = Join-Path $claude "skills\$($s.Name)"
    if ($Link) { Save-Old $dst; New-Item -ItemType SymbolicLink -Path $dst -Target $s.FullName | Out-Null } else { Sync-Dir $s.FullName $dst }
    "skill  $($s.Name) -> $dst"
}
foreach ($a in $agents) {
    $dst = Join-Path $claude "agents\$($a.Name)"
    Save-Old $dst
    if ($Link) { New-Item -ItemType SymbolicLink -Path $dst -Target $a.FullName | Out-Null } else { Copy-Item $a.FullName $dst }
}
"agents $($agents.Count) -> $(Join-Path $claude 'agents')"
if (Test-Path $backup) { "replaced files backed up to $backup" }

# remember where the factory source lives, so the factory can improve itself (reference/self-improvement.md)
$fdir = Join-Path $HOME ".factory"
New-Item -ItemType Directory -Force $fdir | Out-Null
$origin = (git -C $here remote get-url origin 2>$null)
@{ source_repo = $here; origin = $origin; installed = (Get-Date -Format s); linked = [bool]$Link } | ConvertTo-Json | Set-Content (Join-Path $fdir "factory.json") -Encoding utf8
"factory source -> $here (recorded in $(Join-Path $fdir 'factory.json'))"

if ($Project) {
    $cfg = Join-Path $Project ".factory\config.json"
    if (Test-Path $cfg) { "project config already exists: $cfg (left as is)" }
    else {
        New-Item -ItemType Directory -Force (Split-Path $cfg) | Out-Null
        Copy-Item (Join-Path $here "skills\factory\templates\config.example.json") $cfg
        "starter config -> $cfg  (edit it, or run /factory init in Claude Code to fill it in from the project)"
    }
}

# prerequisites
$gh = Get-Command gh -ErrorAction SilentlyContinue
if (-not $gh -and (Test-Path "$env:ProgramFiles\GitHub CLI\gh.exe")) { $gh = "$env:ProgramFiles\GitHub CLI\gh.exe"; "NOTE: gh is installed but not on PATH for this shell; open a new terminal." }
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { "WARNING: git not found. Install Git for Windows: winget install --id Git.Git" }
if (-not $gh) { "WARNING: GitHub CLI not found. Install it:  winget install --id GitHub.cli   then sign in:  gh auth login" }
$blender = Get-ChildItem "C:\Program Files\Blender Foundation\*\blender.exe" -ErrorAction SilentlyContinue | Select-Object -Last 1
if (-not $blender) { "NOTE: Blender not found (needed only for 3D assets). Setup: skills/model-factory/references/setup.md" }

if ($Labels) {
    if (-not $gh) { throw "gh is required for -Labels" }
    if (-not $Repo) { throw "-Labels needs -Repo owner/name" }
    $defs = @(
        @("factory", "5319e7", "Managed by the game factory"),
        @("factory:proposed", "fbca04", "Plan posted, waiting for review: /factory approve N or /factory revise N"),
        @("factory:approved", "0e8a16", "Plan approved by the user"),
        @("factory:in-progress", "1d76db", "Factory is implementing and judging"),
        @("factory:blocked", "d93f0b", "Factory needs a decision from the user"),
        @("factory:review", "c5def5", "PR open, waiting for the user to merge"),
        @("factory:done", "0b6623", "Shipped"),
        @("factory:suggestion", "bfdadc", "Idea from the factory suggester; promote with /factory propose")
    )
    foreach ($d in $defs) { & gh label create $d[0] --color $d[1] --description $d[2] --force -R $Repo | Out-Null; "label $($d[0])" }
}

"`nDone. Open Claude Code in your game's folder and say: /factory propose <what you want>"
