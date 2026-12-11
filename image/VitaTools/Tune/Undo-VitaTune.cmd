@echo off
rem Restores every value VitaTune.ps1 changed, from C:\VitaTools\Tune\tune-backup.json.
net session >nul 2>&1 || (powershell -NoProfile -Command "Start-Process -Verb RunAs -FilePath '%~f0'" & exit /b)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0VitaTune.ps1" -Mode undo
type C:\VitaTools\Tune\tune-log.txt | more
echo Restart once for everything to take effect.
pause
