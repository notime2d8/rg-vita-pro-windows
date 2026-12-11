@echo off
rem Turns off the services and tasks listed in VitaTune.ps1. Undo-VitaTune.cmd puts them back.
net session >nul 2>&1 || (powershell -NoProfile -Command "Start-Process -Verb RunAs -FilePath '%~f0'" & exit /b)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0VitaTune.ps1" -Mode apply
type C:\VitaTools\Tune\tune-log.txt | more
echo Restart once for everything to take effect.
pause
