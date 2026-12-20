@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0RPD-Diagnostics.ps1"
set "RPD_CODE=%ERRORLEVEL%"
pause
exit /b %RPD_CODE%
