# Stops the chooser server started by tools/start_chooser.ps1 (only that process, by its saved pid,
# then any other llama-server still listening on the chooser port).
param([int]$Port = 11440)
$checkout = Split-Path -Parent $PSScriptRoot
$pidFile = "$checkout\.development\chooser\llama-server.pid"
$stopped = $false
if (Test-Path $pidFile) {
    $saved = [int](Get-Content $pidFile -TotalCount 1)
    $process = Get-Process -Id $saved -ErrorAction SilentlyContinue
    if ($process -and $process.ProcessName -like "llama-server*") {
        Stop-Process -Id $saved -Force
        $stopped = $true
    }
    Remove-Item $pidFile -ErrorAction SilentlyContinue
}
$listener = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
if ($listener) {
    $owner = Get-Process -Id $listener.OwningProcess -ErrorAction SilentlyContinue
    if ($owner -and $owner.ProcessName -like "llama-server*") {
        Stop-Process -Id $owner.Id -Force
        $stopped = $true
    }
}
if ($stopped) { "Chooser stopped." } else { "No chooser server was running on port $Port." }
