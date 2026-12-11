@echo off
rem Right-click, Run as administrator. Turns the Mali graphics driver on after
rem a setup that ran on the basic display, then restarts Windows.
rem  - Driver already installed but disabled (Start 4): sets Start 3.
rem  - Driver never installed: installs C:\VitaTools\Mali. HDMI can go blank
rem    until the restart, because Mali then starts over the running desktop.
rem If HDMI stays blank after the restart, turn Mali off again from an
rem administrator prompt (or over SSH) and restart:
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
echo Installing Mali. The screen can go blank; Windows restarts by itself.
shutdown /r /t 180
pnputil /add-driver "%~dp0Mali\maliwddm.inf" /install
shutdown /a >nul 2>&1

:restart
echo Mali is on. Windows restarts in 20 seconds to load it.
shutdown /r /t 20
pause
