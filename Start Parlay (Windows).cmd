@echo off
REM Double-click to set up and start Project Parlay on Windows.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start.ps1" %*
pause
