@echo off
setlocal DisableDelayedExpansion
title Three Courts - Remove
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Manager.ps1" -Remove %*
set "result=%ERRORLEVEL%"
echo(
pause
exit /b %result%
