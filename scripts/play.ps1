param([string]$GodotPath)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot

function Resolve-Godot {
    if ($GodotPath) { return $GodotPath }
    $command = Get-Command godot.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) { return $command.Source }
    if (Test-Path -LiteralPath 'C:\Godot\godot.exe') { return 'C:\Godot\godot.exe' }
    $downloads = Join-Path $env:USERPROFILE 'Downloads'
    $console = Get-ChildItem -LiteralPath $downloads -Filter 'Godot_v4.7.2-stable_win64_console.exe' `
        -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($console) { return $console.FullName }
    throw 'Godot was not found. Pass its path as the first argument to play.cmd.'
}

$executable = Resolve-Godot
# Stamp the commit so builds without .git still show it in the HUD (see scripts/build_revision.gd).
$revision = & git -C $projectRoot rev-parse HEAD 2>$null
if ($LASTEXITCODE -eq 0 -and $revision) {
    Set-Content -LiteralPath (Join-Path $projectRoot 'build_revision.txt') -Value $revision.Trim() -Encoding ascii
}
Write-Host "Launching game from $projectRoot"
# The import step can return a non-zero code even when it succeeds, so it never blocks launch.
& $executable --headless --path $projectRoot --import | Out-Null
& $executable --path $projectRoot
exit 0
