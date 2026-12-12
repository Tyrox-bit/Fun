@echo off
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Tools\Windows\Play.ps1" %*
if errorlevel 1 pause
