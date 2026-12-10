@echo off
title PS1 to Wii U Forwarder Builder
if "%~1"=="" (
    echo Drag a PlayStation game file or folder onto this application.
    pause
    exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Build-Forwarder.ps1" "%~1"
pause
