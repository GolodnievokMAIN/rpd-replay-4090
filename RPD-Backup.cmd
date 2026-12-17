@echo off
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0RPD-Backup.ps1"
pause
