# Starts the local Ollama server (if it is not already running) and checks that the Qwen model is installed.
param(
    [string]$Model = 'qwen3:4b-instruct-2507-q4_K_M',
    [string]$ModelsDirectory = 'F:\ollama\models',
    [int]$StartupTimeoutSeconds = 90,
    [int]$ContextLength = 8192
)

$ErrorActionPreference = 'Stop'
$hostAddress = '127.0.0.1:11434'
$baseUrl = "http://$hostAddress"
$projectRoot = Split-Path -Parent $PSScriptRoot
$stateDirectory = Join-Path $projectRoot '.development/local-qwen'
$ollama = (Get-Command ollama.exe -ErrorAction SilentlyContinue | Select-Object -First 1).Source
if (-not $ollama) { $ollama = Join-Path $env:USERPROFILE 'scoop/apps/ollama/current/ollama.exe' }
if (-not (Test-Path -LiteralPath $ollama)) { throw "Ollama was not found at $ollama. Install Ollama or update this path." }

function Get-Tags { Invoke-RestMethod -Uri "$baseUrl/api/tags" -TimeoutSec 2 }

# Nine residents need about 4.5k tokens, so the 4096 default overflows. The marker records the
# context this script started the server with; a server started any other way is restarted.
$marker = Join-Path $stateDirectory 'context-length.txt'
$tags = $null
try { $tags = Get-Tags } catch { }
if ($tags) {
    $running = if (Test-Path -LiteralPath $marker) { (Get-Content -LiteralPath $marker -Raw).Trim() } else { '' }
    if ($running -eq "$ContextLength") {
        Write-Host 'Ollama is already running.'
    } else {
        Write-Host "Restarting Ollama with a $ContextLength-token context..."
        Get-Process -Name ollama -ErrorAction SilentlyContinue | Stop-Process -Force
        Start-Sleep -Seconds 2
        $tags = $null
    }
}
if (-not $tags) {
    if (-not (Test-Path -LiteralPath $ModelsDirectory)) { throw "The Ollama model directory was not found at $ModelsDirectory." }
    New-Item -ItemType Directory -Force -Path $stateDirectory | Out-Null
    $env:OLLAMA_MODELS = $ModelsDirectory
    $env:OLLAMA_HOST = $hostAddress
    $env:OLLAMA_NO_CLOUD = '1'
    $env:OLLAMA_CONTEXT_LENGTH = "$ContextLength"
    Write-Host 'Starting Ollama...'
    $null = Start-Process -FilePath $ollama -ArgumentList 'serve' -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput (Join-Path $stateDirectory 'ollama-server.log') `
        -RedirectStandardError (Join-Path $stateDirectory 'ollama-server.err.log')
    $deadline = (Get-Date).AddSeconds($StartupTimeoutSeconds)
    $tags = $null
    while (-not $tags -and (Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 500
        try { $tags = Get-Tags } catch { }
    }
    if (-not $tags) { throw "Ollama did not respond within $StartupTimeoutSeconds seconds. See $stateDirectory." }
    Set-Content -LiteralPath $marker -Value $ContextLength
}

if (-not ($tags.models | Where-Object { $_.name -eq $Model })) {
    throw "Model '$Model' is not installed. Run 'ollama list' to see what is. Nothing was downloaded."
}
Write-Host "Local model ready: $Model at $baseUrl/v1/chat/completions"
