@echo off
setlocal
rem Starts both inference engines, then the game:
rem   1. Ollama with the Qwen3 4B thought writer (port 11434)
rem   2. llama-server with the Decider 2B chooser (port 11440)
rem   3. the game
rem In the game's Settings, turn on "Fast chooser" once (URL http://127.0.0.1:11440); it is saved.
rem Stop the chooser afterwards with tools\stop_chooser.ps1.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\start-local-qwen.ps1"
if errorlevel 1 (
    echo.
    echo Local Qwen startup failed. See .development\local-qwen for server logs.
    pause
    exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\start_chooser.ps1"
if errorlevel 1 (
    echo.
    echo The chooser did not start. See .development\chooser for server logs.
    pause
    exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\play.ps1"
if errorlevel 1 (
    echo.
    echo The game did not launch. Check that Godot is installed ^(C:\Godot\godot.exe^).
    pause
    exit /b 1
)
exit /b 0
