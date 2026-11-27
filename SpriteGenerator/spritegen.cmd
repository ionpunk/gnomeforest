@echo off
setlocal
if not defined SPRITEGEN_COMFYUI set "SPRITEGEN_COMFYUI=F:\GnomeWorld\ComfyUI\ComfyUI_windows_portable"
set "SPRITEGEN_PYTHON=%SPRITEGEN_COMFYUI%\python_embeded\python.exe"
if not exist "%SPRITEGEN_PYTHON%" (
    >&2 echo ComfyUI Python is missing at "%SPRITEGEN_PYTHON%". Set SPRITEGEN_COMFYUI to your portable ComfyUI folder.
    exit /b 1
)
"%SPRITEGEN_PYTHON%" -u "%~dp0spritegen.py" %*
exit /b %errorlevel%
