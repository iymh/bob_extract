@echo off
rem Double-click launcher for Install-BobIDEOnArm.ps1 (bypasses execution policy for this run only)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-BobIDEOnArm.ps1" -Launch %*
pause
