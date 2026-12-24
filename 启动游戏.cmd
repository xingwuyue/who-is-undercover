@echo off
setlocal
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dpn0.ps1" %*
set "show_rc=%ERRORLEVEL%"
if not "%show_rc%"=="0" if /i not "%~1"=="-QA" pause
exit /b %show_rc%
