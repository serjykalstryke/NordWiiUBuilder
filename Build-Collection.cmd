@echo off
setlocal DisableDelayedExpansion
title Nord Wii U Builder - PS1 Collection
if "%~1"=="" goto usage
if not "%~2"=="" goto usage
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Build-Forwarder.ps1" -InputPath "%~1" -Collection
set "RESULT=%ERRORLEVEL%"
pause
exit /b %RESULT%
:usage
echo Drag one collection folder here. Each game belongs in its own subfolder.
pause
exit /b 1
