@echo off
setlocal
node "%~dp0tools\recording\guess.mjs" "%~1"
set "res=%errorlevel%"
if /i not "%~2"=="-QA" pause
exit /b %res%
