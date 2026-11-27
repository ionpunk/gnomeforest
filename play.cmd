@echo off
setlocal
if "%~1"=="" (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\play.ps1"
) else (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\play.ps1" -GodotPath "%~1"
)
set "GNOME_EXIT=%ERRORLEVEL%"
if not "%GNOME_EXIT%"=="0" pause
exit /b %GNOME_EXIT%
