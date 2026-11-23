param(
    [ValidateSet('main', 'pr', 'current')]
    [string]$Target = 'main',
    [string]$Identifier,
    [string]$GodotPath
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot

function Invoke-Git {
    param(
        [Parameter(Mandatory)] [string]$WorkingDirectory,
        [Parameter(Mandatory)] [string[]]$Arguments,
        [string]$FailureMessage = 'Git command failed.'
    )

    $output = @(& git -C $WorkingDirectory @Arguments)
    if ($LASTEXITCODE -ne 0) { throw $FailureMessage }
    return $output
}

function Get-Worktrees {
    $lines = Invoke-Git -WorkingDirectory $projectRoot -Arguments @('worktree', 'list', '--porcelain') `
        -FailureMessage 'Could not inspect Git worktrees.'
    $worktrees = @()
    $record = $null
    foreach ($line in $lines) {
        if ($line -like 'worktree *') {
            if ($null -ne $record) { $worktrees += [pscustomobject]$record }
            $record = @{ path = $line.Substring(9); branch = ''; detached = $false }
        } elseif ($line -like 'branch *' -and $null -ne $record) {
            $record.branch = $line.Substring(7) -replace '^refs/heads/', ''
        } elseif ($line -eq 'detached' -and $null -ne $record) {
            $record.detached = $true
        }
    }
    if ($null -ne $record) { $worktrees += [pscustomobject]$record }
    return $worktrees
}

function Get-MainWorktree {
    $main = Get-Worktrees | Where-Object branch -eq 'main' | Select-Object -First 1
    if (-not $main) { throw 'No local main worktree is registered. Keep the project folder on main.' }
    return $main.path
}

function Sync-Main {
    param([Parameter(Mandatory)] [string]$MainPath)

    $branch = (Invoke-Git -WorkingDirectory $MainPath -Arguments @('branch', '--show-current') `
        -FailureMessage 'Could not read the main worktree branch.').Trim()
    if ($branch -ne 'main') { throw "The main worktree is on '$branch', not 'main'." }

    & git -C $MainPath fetch --prune origin main
    if ($LASTEXITCODE -ne 0) {
        Write-Warning 'GitHub could not be reached; launching the local main checkout.'
        return
    }

    $counts = (Invoke-Git -WorkingDirectory $MainPath -Arguments @('rev-list', '--left-right', '--count', 'main...origin/main') `
        -FailureMessage 'Could not compare main with origin/main.').Trim() -split '\s+'
    $ahead = [int]$counts[0]
    $behind = [int]$counts[1]
    if ($ahead -gt 0) {
        throw 'Local main has commits not on GitHub. Publish changes through a ticket branch and PR before launching main.'
    }
    if ($behind -eq 0) { return }

    $dirty = @(Invoke-Git -WorkingDirectory $MainPath -Arguments @('status', '--porcelain', '--untracked-files=no') `
        -FailureMessage 'Could not check the main worktree status.')
    if ($dirty.Count -gt 0) {
        throw 'main is behind origin/main and has tracked edits. Preserve or commit those edits before syncing.'
    }

    Invoke-Git -WorkingDirectory $MainPath -Arguments @('merge', '--ff-only', 'origin/main') `
        -FailureMessage 'Could not fast-forward main to origin/main.' | Out-Null
}

function Resolve-Godot {
    if ($GodotPath) { return $GodotPath }
    $command = Get-Command godot.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) { return $command.Source }

    $downloads = Join-Path $env:USERPROFILE 'Downloads'
    $console = Get-ChildItem -LiteralPath $downloads -Filter 'Godot_v4.7.2-stable_win64_console.exe' `
        -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($console) { return $console.FullName }
    throw 'Godot 4.7.2 console was not found. Pass its path as the last argument to play.cmd.'
}

function Start-Game {
    param([Parameter(Mandatory)] [string]$Path)
    $executable = Resolve-Godot
    Write-Host "Launching game from $Path"
    & $executable --headless --path $Path --import
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    & $executable --path $Path
    exit $LASTEXITCODE
}

if ($Target -eq 'current') {
    Start-Game -Path $projectRoot
}

$mainPath = Get-MainWorktree
if ($Target -eq 'main') {
    Sync-Main -MainPath $mainPath
    Start-Game -Path $mainPath
}

$pullRequest = 0
if (-not [int]::TryParse($Identifier, [ref]$pullRequest) -or $pullRequest -lt 1) {
    throw 'Use: play.cmd pr <pull-request-number> [Godot-console-path].'
}

$remoteRef = "refs/remotes/origin/pr/$pullRequest"
& git -C $mainPath fetch origin "+pull/$pullRequest/head:$remoteRef"
if ($LASTEXITCODE -ne 0) { throw "Could not fetch pull request #$pullRequest from GitHub." }

$reviewRoot = Join-Path $mainPath '.development/review-worktrees'
$reviewPath = Join-Path $reviewRoot "pr-$pullRequest"
$worktrees = Get-Worktrees
$existing = $worktrees | Where-Object {
    [IO.Path]::GetFullPath($_.path).TrimEnd('\') -ieq [IO.Path]::GetFullPath($reviewPath).TrimEnd('\')
} | Select-Object -First 1

if ($existing) {
    $status = @(Invoke-Git -WorkingDirectory $reviewPath -Arguments @('status', '--porcelain') `
        -FailureMessage 'Could not check the existing PR worktree.')
    if ($status.Count -gt 0) { throw "PR worktree has local changes; preserving it at $reviewPath." }
    Invoke-Git -WorkingDirectory $reviewPath -Arguments @('switch', '--detach', $remoteRef) `
        -FailureMessage "Could not update the PR worktree at $reviewPath." | Out-Null
} else {
    if (Test-Path -LiteralPath $reviewPath) {
        throw "The review folder exists but is not a registered worktree: $reviewPath"
    }
    New-Item -ItemType Directory -Force -Path $reviewRoot | Out-Null
    Invoke-Git -WorkingDirectory $mainPath -Arguments @('worktree', 'add', '--detach', $reviewPath, $remoteRef) `
        -FailureMessage "Could not create a worktree for PR #$pullRequest." | Out-Null
}

Start-Game -Path $reviewPath
