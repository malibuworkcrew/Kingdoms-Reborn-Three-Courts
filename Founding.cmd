@echo off
setlocal DisableDelayedExpansion
title Kingdoms Reborn - Three Courts
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NoLogo -ExecutionPolicy Bypass -STA -File "%~dp0src\picker\Play.ps1" -ShowHost
set "result=%ERRORLEVEL%"
if not "%result%"=="0" pause
exit /b %result%
