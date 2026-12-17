@echo off
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0RPD-Check.ps1"
pause
