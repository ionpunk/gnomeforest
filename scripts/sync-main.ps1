#requires -Version 7.0
param([switch]$AllowOffline)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path

function Invoke-Git([string[]]$Arguments) {
    $output = @(& git -C $root @Arguments 2>&1)
    if ($LASTEXITCODE -ne 0) {
        throw "git $($Arguments -join ' ') failed: $($output -join [Environment]::NewLine)"
    }
    return $output
}

$branch = (Invoke-Git @('branch', '--show-current')).Trim()
if ($branch -ne 'main') { throw "Base checkout is on '$branch'; expected 'main'." }

try {
    Invoke-Git @('fetch', 'origin', 'main') | Out-Null
} catch {
    if (-not $AllowOffline) { throw }
    Write-Warning 'GitHub could not be reached; launching the local main checkout.'
    return
}
$counts = (Invoke-Git @('rev-list', '--left-right', '--count', 'main...origin/main')).Trim() -split '\s+'
$ahead = [int]$counts[0]
$behind = [int]$counts[1]

if ($ahead -gt 0) { throw "main has $ahead local commit(s) absent from origin/main; preserving them without syncing." }
if ($behind -eq 0) {
    Write-Output 'main is current with origin/main.'
    return
}

$output = @(& git -C $root merge --ff-only origin/main 2>&1)
if ($LASTEXITCODE -ne 0) {
    throw "Could not fast-forward main by $behind commit(s). Git preserved the local checkout: $($output -join [Environment]::NewLine)"
}

Write-Output "Fast-forwarded main by $behind commit(s); Git preserved compatible local changes."
