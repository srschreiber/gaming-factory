# A game's own version of the factory: a branch of the factory repo, checked out beside the general one.
# See reference/game-branch.md.
#
#   game-branch.ps1 -Game gullfjord            # create it, or bring it up to date with the general factory
#   game-branch.ps1 -Game gullfjord -Status    # only show where it is and what differs
#
# Prints the folder to read the factory from. Never pushes, never touches the general checkout's files or ~/.claude.
param([Parameter(Mandatory)][ValidatePattern('^[a-z0-9][a-z0-9-]*$')][string]$Game, [switch]$Status,
      [string]$Source, [string]$Dir, [string]$UserName = "gaming-factory", [string]$UserEmail = "factory@localhost")
$ErrorActionPreference = "Stop"
if (-not $Source) { $Source = (Get-Content (Join-Path $HOME ".factory\factory.json") -Raw | ConvertFrom-Json).source_repo }
if (-not $Dir) { $Dir = Join-Path $HOME ".factory\games\$Game" }
$branch = "game/$Game"
function Git-In($where) { $ErrorActionPreference = "Continue"; $out = & git -C $where @args; if ($LASTEXITCODE) { throw "git $args failed in $where" }; $out }

$base = (Git-In $Source symbolic-ref --short refs/remotes/origin/HEAD) -replace '^origin/', ''
& git -C $Source show-ref --verify --quiet "refs/heads/$branch"; $exists = $LASTEXITCODE -eq 0
if (-not (Test-Path $Dir)) {
    if ($Status) { "no folder for $branch yet"; return }
    New-Item -ItemType Directory -Force (Split-Path $Dir) | Out-Null
    if ($exists) { Git-In $Source worktree add -q $Dir $branch } else { Git-In $Source worktree add -q $Dir -b $branch $base }
}
$on = Git-In $Dir rev-parse --abbrev-ref HEAD
if ($on -ne $branch) { throw "$Dir is on $on, not on $branch" }
if (-not $Status) {
    if (Git-In $Dir status --porcelain) { "NOTE: unsaved changes in $Dir, not updated from $base" }
    else {
        $ErrorActionPreference = "Continue"
        & git -C $Dir -c "user.name=$UserName" -c "user.email=$UserEmail" merge -q --no-edit $base
        $bad = $LASTEXITCODE; $ErrorActionPreference = "Stop"
        if ($bad) { Git-In $Dir merge --abort; "CONFLICT: $base does not merge into $branch by itself; merge it by hand in $Dir" }
    }
}
"folder:  $Dir"
"behind:  $(Git-In $Dir rev-list --count "HEAD..$base") commits of $base"
"differs: $((Git-In $Dir diff --name-only "$base...HEAD") -join ', ')"
