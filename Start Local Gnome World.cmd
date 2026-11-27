@echo off
set "LAUNCHER=%~dp0.development\local-play\launch-local.ps1"
if not exist "%LAUNCHER%" (
    echo Local launcher is missing: "%LAUNCHER%"
    pause
    exit /b 1
)
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%LAUNCHER%"
if errorlevel 1 pause
