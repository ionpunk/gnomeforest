# Runs every tests/*_smoke.gd headless and prints a compact summary.
#
# Usage: powershell -File tools/run_smoke.ps1 [-Filter <substring>] [-Snapshot] [-Jobs <n>] [-TimeoutSeconds <s>]
#
#   -Snapshot        Test a copy of the working tree (made with robocopy, incremental) instead of the
#                    live folder, so you can keep editing while the suite runs. The summary is for the
#                    files as they were when the snapshot was taken.
#   -Jobs            Tests run in parallel (default 4), each worker with its own scratch APPDATA.
#   -TimeoutSeconds  A test running longer than this is killed and counted as failed (default 240), so
#                    one hung test can no longer stall a run.
#
# Logs always go to <checkout>\.development\smoke-logs\<test>.log.
param([string]$Filter = "", [switch]$Snapshot, [int]$Jobs = 4, [int]$TimeoutSeconds = 240)
$ErrorActionPreference = "Continue"
$checkout = Split-Path -Parent $PSScriptRoot
$logDir = (New-Item -ItemType Directory -Force "$checkout\.development\smoke-logs").FullName
$godot = (Get-Command godot -ErrorAction SilentlyContinue).Source
if (-not $godot) { $godot = "C:\Godot\godot.exe" }

$root = $checkout
if ($Snapshot) {
    $root = "$env:TEMP\gnome-snapshot-$(Split-Path -Leaf $checkout)"
    $null = robocopy $checkout $root /MIR /XD .git .development /XF "*.log" /NFL /NDL /NJH /NJS /NP /MT:8
}
Set-Location $root
$scratch = "$env:TEMP\gnome-test-$(Split-Path -Leaf $root)"

function Start-Godot($argList, $log, $appdata) {
    $env:APPDATA = (New-Item -ItemType Directory -Force $appdata).FullName
    $process = Start-Process -FilePath $godot -ArgumentList $argList -NoNewWindow -PassThru `
        -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    # Touching Handle makes PowerShell keep the process handle, which ExitCode needs after it exits.
    $null = $process.Handle
    return $process
}
function Merge-ErrLog($log) {
    # The child may still hold the files for a moment after it exits, so retry a few times.
    for ($try = 0; $try -lt 20; $try++) {
        try {
            if (Test-Path "$log.err") {
                $text = [IO.File]::ReadAllText("$log.err")
                [IO.File]::AppendAllText($log, $text)
                Remove-Item "$log.err" -ErrorAction Stop
            }
            return
        } catch { Start-Sleep -Milliseconds 250 }
    }
}

# Import first (builds the class cache), single process.
$importLog = "$logDir\_import.log"
$p = Start-Godot @("--headless", "--path", ".", "--import") $importLog "$scratch-import"
if (-not $p.WaitForExit(300000)) { $p.Kill() }
Merge-ErrLog $importLog

$tests = @(Get-ChildItem tests\*_smoke.gd | Where-Object { $_.Name -like "*$Filter*" })
$queue = [System.Collections.Queue]::new($tests)
$slots = @{}      # slot index -> @{Process; Test; Log; Started}
$failed = @(); $passed = 0
$Jobs = [Math]::Max(1, $Jobs)
while ($queue.Count -gt 0 -or $slots.Count -gt 0) {
    for ($slot = 0; $slot -lt $Jobs -and $queue.Count -gt 0; $slot++) {
        if ($slots.ContainsKey($slot)) { continue }
        $t = $queue.Dequeue()
        $log = "$logDir\$($t.BaseName).log"
        $proc = Start-Godot @("--headless", "--path", ".", "--script", "res://tests/$($t.Name)") $log "$scratch-$slot"
        $slots[$slot] = @{Process = $proc; Test = $t; Log = $log; Started = Get-Date}
    }
    Start-Sleep -Milliseconds 300
    foreach ($slot in @($slots.Keys)) {
        $run = $slots[$slot]
        $timedOut = ((Get-Date) - $run.Started).TotalSeconds -gt $TimeoutSeconds
        if ($run.Process.HasExited -or $timedOut) {
            if ($timedOut -and -not $run.Process.HasExited) {
                Stop-Process -Id $run.Process.Id -Force -ErrorAction SilentlyContinue
                Add-Content $run.Log "ERROR: FAIL timed out after $TimeoutSeconds seconds and was killed"
                $code = 124
            } else {
                $run.Process.WaitForExit()
                $code = $run.Process.ExitCode
            }
            Merge-ErrLog $run.Log
            if ($code -eq 0) { $passed++ } else { $failed += $run.Test.Name }
            $slots.Remove($slot)
        }
    }
}
"PASSED: $passed  FAILED: $($failed.Count)  (logs in .development/smoke-logs)"
foreach ($f in ($failed | Sort-Object)) {
    "--- $f"
    Get-Content "$logDir\$([IO.Path]::GetFileNameWithoutExtension($f)).log" | Where-Object { $_ -match "FAIL|SCRIPT ERROR|Parse Error" } | Select-Object -First 6
}
if ($failed.Count -gt 0) { exit 1 }
