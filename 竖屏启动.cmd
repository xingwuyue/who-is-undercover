@echo off
setlocal
chcp 65001 >nul
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0启动游戏.ps1" -Portrait %*
set "show_rc=%ERRORLEVEL%"
if not "%show_rc%"=="0" if /i not "%~1"=="-QA" pause
exit /b %show_rc%

