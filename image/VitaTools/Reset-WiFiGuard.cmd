@echo off
rem Run as administrator. The Wi-Fi driver stops using the radio after
rem Windows has crashed twice in a row while it was running (its crash-loop
rem guard). This shows the guard's counters, clears them and restarts the
rem Wi-Fi device. It is what the driver's own "rtwdiag.ps1 arm" does.
setlocal
set "KEY=HKLM\SYSTEM\CurrentControlSet\Services\rtw89win\Parameters"
set "LOG=%~dp0wifi-guard.log"
echo [%DATE% %TIME%] before >> "%LOG%"
reg query "%KEY%" /v BootAttempts >> "%LOG%" 2>&1
reg query "%KEY%" /v ArmRunning >> "%LOG%" 2>&1
echo Guard before:
reg query "%KEY%" /v BootAttempts 2>nul | find "BootAttempts"
reg query "%KEY%" /v ArmRunning 2>nul | find "ArmRunning"
reg add "%KEY%" /v BootAttempts /t REG_DWORD /d 0 /f >> "%LOG%" 2>&1
if errorlevel 1 (
  echo Could not write the registry. Run this as administrator.
  pause
  exit /b 1
)
reg add "%KEY%" /v ArmRunning /t REG_DWORD /d 0 /f >> "%LOG%" 2>&1
echo Guard cleared. Restarting the Wi-Fi device ...
for /f "tokens=*" %%I in ('powershell -NoProfile -Command "(Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -like 'PCI\VEN_10EC&DEV_B852*' } | Select-Object -First 1).InstanceId"') do set "DEV=%%I"
if not defined DEV (
  echo The Wi-Fi card is not on the PCI bus in this boot. Restart Windows.
  echo [%DATE% %TIME%] device absent >> "%LOG%"
  pause
  exit /b 0
)
pnputil /restart-device "%DEV%" >> "%LOG%" 2>&1
echo Done. Wi-Fi should appear in the taskbar within a minute. If not,
echo restart Windows. The log is %LOG%
pause
