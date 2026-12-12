@echo off
title BACKROOMS Setup
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Tools\Windows\Setup.ps1"
echo.
pause
