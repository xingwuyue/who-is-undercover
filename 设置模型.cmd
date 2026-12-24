@echo off
setlocal
powershell.exe -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0tools\windows\ModelSettings.ps1"
exit /b %ERRORLEVEL%
