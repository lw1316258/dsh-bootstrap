@echo off
setlocal
echo == DSH ?????? ==
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup-desktop.ps1"
echo.
pause