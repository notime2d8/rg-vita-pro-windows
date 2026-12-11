@echo off
rem Right-click, Run as administrator. Runs the first-start setup again (apps,
rem runtimes, Vita defaults, VitaControl); each step skips what is already done.
rem The log is C:\VitaTools\Setup\FirstSetup.log.
net session >nul 2>&1 || (echo Run this as administrator. & pause & exit /b 1)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Vita-FirstSetup.ps1"
echo.
pause
