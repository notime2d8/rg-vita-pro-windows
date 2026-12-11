@echo off
rem Right-click, Run as administrator. Sets up key-only SSH for testing;
rem see Enable-VitaSsh.ps1. "Enable-VitaSsh.cmd -Disable" turns it off.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Enable-VitaSsh.ps1" %*
echo.
pause
