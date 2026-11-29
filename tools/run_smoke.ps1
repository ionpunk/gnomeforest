# Runs every tests/*_smoke.gd headless against a scratch APPDATA and prints a compact summary.
# Usage: powershell -File tools/run_smoke.ps1 [-Filter <substring>]
param([string]$Filter = "")
$ErrorActionPreference = "Continue"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$godot = (Get-Command godot -ErrorAction SilentlyContinue).Source
if (-not $godot) { $godot = "C:\Godot\godot.exe" }
function Invoke-Godot($argList, $log) {
    $p = Start-Process -FilePath $godot -ArgumentList $argList -NoNewWindow -Wait -PassThru `
        -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    if (Test-Path "$log.err") { Get-Content "$log.err" | Add-Content $log; Remove-Item "$log.err" }
    return $p.ExitCode
}
# One scratch APPDATA per checkout, so parallel worktree runs do not collide.
$env:APPDATA = (New-Item -ItemType Directory -Force "$env:TEMP\gnome-test-$(Split-Path -Leaf $root)").FullName
$logDir = (New-Item -ItemType Directory -Force "$root\.development\smoke-logs").FullName
$null = Invoke-Godot @("--headless","--path",".","--import") "$logDir\_import.log"
$failed = @(); $passed = 0
$tests = Get-ChildItem tests\*_smoke.gd | Where-Object { $_.Name -like "*$Filter*" }
foreach ($t in $tests) {
    $log = "$logDir\$($t.BaseName).log"
    $code = Invoke-Godot @("--headless","--path",".","--script","res://tests/$($t.Name)") $log
    if ($code -eq 0) { $passed++ } else { $failed += $t.Name }
}
"PASSED: $passed  FAILED: $($failed.Count)  (logs in .development/smoke-logs)"
foreach ($f in $failed) {
    "--- $f"
    Get-Content "$logDir\$([IO.Path]::GetFileNameWithoutExtension($f)).log" | Where-Object { $_ -match "FAIL|SCRIPT ERROR|Parse Error" } | Select-Object -First 6
}
if ($failed.Count -gt 0) { exit 1 }
