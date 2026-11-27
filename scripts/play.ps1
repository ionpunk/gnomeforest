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
Write-Host "Launching game from $projectRoot"
& $executable --headless --path $projectRoot --import
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $executable --path $projectRoot
exit $LASTEXITCODE
