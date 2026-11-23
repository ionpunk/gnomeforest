param([string]$GodotPath)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$currentBranch = (& git -C $projectRoot branch --show-current).Trim()
$branches = @(& git -C $projectRoot branch --format='%(refname:short)' | Where-Object { $_ })
if ($LASTEXITCODE -ne 0) { throw 'Could not read local Git branches.' }

Write-Host 'Choose a game version:'
Write-Host "  0. Current working tree ($currentBranch)"
for ($index = 0; $index -lt $branches.Count; $index++) {
    Write-Host "  $($index + 1). $($branches[$index])"
}

do {
    $choice = Read-Host 'Branch number'
    $number = 0
    $valid = [int]::TryParse($choice, [ref]$number) -and $number -ge 0 -and $number -le $branches.Count
    if (-not $valid) { Write-Host "Enter a number from 0 to $($branches.Count)." }
} until ($valid)

$targetPath = $projectRoot
if ($number -gt 0) {
    $branch = $branches[$number - 1]
    $worktrees = @()
    $record = @{}
    foreach ($line in @(& git -C $projectRoot worktree list --porcelain)) {
        if ($line -like 'worktree *') {
            if ($record.ContainsKey('branch')) { $worktrees += [pscustomobject]$record }
            $record = @{ path = $line.Substring(9) }
        } elseif ($line -like 'branch *') {
            $record.branch = $line.Substring(7) -replace '^refs/heads/', ''
        }
    }
    if ($record.ContainsKey('branch')) { $worktrees += [pscustomobject]$record }
    if ($LASTEXITCODE -ne 0) { throw 'Could not inspect Git worktrees.' }

    $existing = $worktrees | Where-Object branch -eq $branch | Select-Object -First 1
    if ($existing) {
        $targetPath = $existing.path
    } else {
        $safeName = $branch -replace '[^A-Za-z0-9._-]', '-'
        $targetPath = Join-Path $projectRoot ".development/launch-worktrees/$safeName"
        if (Test-Path -LiteralPath $targetPath) {
            throw "The launcher folder already exists but is not a registered worktree: $targetPath"
        }
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $targetPath) | Out-Null
        & git -C $projectRoot worktree add $targetPath $branch
        if ($LASTEXITCODE -ne 0) { throw "Could not create a worktree for '$branch'." }
    }
}

if (-not $GodotPath) {
    $GodotPath = (Get-Command godot.exe -ErrorAction SilentlyContinue | Select-Object -First 1).Source
}
if (-not $GodotPath) {
    $download = Join-Path $env:USERPROFILE 'Downloads/Godot_v4.7.2-stable_win64.exe'
    $GodotPath = (Get-ChildItem -LiteralPath $download -Filter '*_console.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1).FullName
}
if (-not $GodotPath) { throw 'Godot 4.7 was not found. Pass the Godot console executable to play.cmd.' }

Write-Host "Launching '$(& git -C $targetPath branch --show-current)' from $targetPath"
& $GodotPath --headless --path $targetPath --import
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $GodotPath --path $targetPath
exit $LASTEXITCODE
