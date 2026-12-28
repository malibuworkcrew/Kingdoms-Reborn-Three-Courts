@echo off
setlocal DisableDelayedExpansion
title Three Courts - Founding
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0src\Founding.ps1"  %*
set "result=%ERRORLEVEL%"
echo(
pause
exit /b %result%
