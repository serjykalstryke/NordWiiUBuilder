@echo off
title Nord Wii U Builder - Native PS1
if "%~1"=="" (
    echo Drag a PlayStation game file or folder onto this application.
    pause
    exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Build-Forwarder.ps1" "%~1" -Native
set "RESULT=%ERRORLEVEL%"
pause
exit /b %RESULT%