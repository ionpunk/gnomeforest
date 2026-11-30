# Starts the System 1 chooser: Decider 2B (Q4_K_M) on llama.cpp's llama-server, port 11440.
#
# Usage: powershell -NoProfile -File tools/start_chooser.ps1 [-Port 11440] [-Model <gguf>] [-Wait 120]
#
# The model and llama.cpp stay on F:. Logs go to .development\chooser\ in this checkout. The server
# keeps running after this script exits; stop it with tools/stop_chooser.ps1. Then turn on
# "Fast chooser: Picks actions" in the game's Settings (URL http://127.0.0.1:11440).
param(
    [int]$Port = 11440,
    [string]$Model = "F:\GnomeWorld\models\decision\Mapika_decider-2b-GGUF\decider-2b-v12-Q4_K_M.gguf",
    [string]$Server = "F:\GnomeWorld\llama.cpp\bin\llama-server.exe",
    [int]$Wait = 120
)
$ErrorActionPreference = "Stop"
$checkout = Split-Path -Parent $PSScriptRoot
$logDir = (New-Item -ItemType Directory -Force "$checkout\.development\chooser").FullName
if (-not (Test-Path $Server)) { throw "llama-server not found at $Server" }
if (-not (Test-Path $Model)) { throw "Decider model not found at $Model" }

try {
    $health = Invoke-RestMethod "http://127.0.0.1:$Port/health" -TimeoutSec 2
    if ($health.status -eq "ok") { "A server is already answering on port $Port."; exit 0 }
} catch {}

# -ngl 99: every layer on the GPU (about 1.5 GB). -c 4096 with one slot: a chooser prompt is about
# 500-900 tokens. The prompt cache is on but gains nothing for this Qwen3.5-based model (its recurrent
# layers cannot resume from a shared prefix), so --cache-ram is kept small.
$arguments = @(
    "-m", "`"$Model`"", "--host", "127.0.0.1", "--port", "$Port",
    "-ngl", "99", "-c", "4096", "--parallel", "1",
    "--cache-ram", "512", "--no-webui",
    "--log-file", "`"$logDir\llama-server.log`""
)
$process = Start-Process -FilePath $Server -ArgumentList $arguments -WindowStyle Hidden -PassThru `
    -RedirectStandardOutput "$logDir\llama-server.out" -RedirectStandardError "$logDir\llama-server.err"
Set-Content -Path "$logDir\llama-server.pid" -Value $process.Id
for ($elapsed = 0; $elapsed -lt $Wait; $elapsed += 2) {
    Start-Sleep -Seconds 2
    if ($process.HasExited) { throw "llama-server exited early (code $($process.ExitCode)); see $logDir\llama-server.err" }
    try {
        if ((Invoke-RestMethod "http://127.0.0.1:$Port/health" -TimeoutSec 2).status -eq "ok") {
            "Chooser ready on http://127.0.0.1:$Port (pid $($process.Id)). Logs: $logDir"
            exit 0
        }
    } catch {}
}
throw "llama-server did not report healthy within $Wait seconds; see $logDir"
