@echo off
rem Right-click, Run as administrator. Turns the Mali graphics driver on after
rem a setup that ran on the basic display.
rem  - Driver already installed but disabled (Start 4): sets Start 3 and
rem    restarts Windows, since the driver loads at start.
rem  - Driver never installed: installs C:\VitaTools\Mali, which starts over
rem    the running desktop (the screen can blink); no restart.
rem If the screen stays blank, turn Mali off again from an administrator
rem prompt (or over SSH) and restart:
rem   reg add HKLM\SYSTEM\CurrentControlSet\Services\maliwddm /v Start /t REG_DWORD /d 4 /f
setlocal
net session >nul 2>&1 || (echo Run this as administrator. & pause & exit /b 1)
reg query HKLM\SYSTEM\CurrentControlSet\Services\maliwddm /v Start >nul 2>&1 || goto install
rem The setup repair removes Mali from the driver store and leaves Start=4.
pnputil /enum-drivers | findstr /i /c:"maliwddm.inf" >nul 2>&1 || goto install
reg add HKLM\SYSTEM\CurrentControlSet\Services\maliwddm /v Start /t REG_DWORD /d 3 /f || (pause & exit /b 1)
goto restart

:install
if not exist "%~dp0Mali\maliwddm.inf" (echo %~dp0Mali\maliwddm.inf is missing. & pause & exit /b 1)
echo Installing Mali. The screen can blink while it takes over.
pnputil /add-driver "%~dp0Mali\maliwddm.inf" /install
if errorlevel 3010 if not errorlevel 3011 goto restart
echo Mali is on.
pause
exit /b 0

:restart
echo Mali is on. Windows restarts in 20 seconds to load it.
shutdown /r /t 20
pause
