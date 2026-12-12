@echo off
setlocal DisableDelayedExpansion
title Nord Wii U Builder - Native Titles
if "%~1"=="" (
    echo Drag a PlayStation game file or folder, or a Nintendo 3DS game file, here.
    pause
    exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Build-Forwarder.ps1" "%~1" -Native
set "RESULT=%ERRORLEVEL%"
pause
exit /b %RESULT%
