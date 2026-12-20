@echo off
setlocal
rem Vita Pro hardware staging for the Windows 11 Pro deployment card.
rem Called twice by deploy-vita-sd.cmd: "WinPE" before the image is applied
rem and "Windows" after it, with W: the new Windows volume.
set "MEDIA=%~1"
set "PHASE=%~2"
set "HARDWARE=%MEDIA%\VitaHardware"
set "LOG=%MEDIA%\VitaHardware.log"
if not exist W:\VITAWINDOWS.tag exit /b 1
if not exist "%MEDIA%\VITAPE.TAG" exit /b 1
if /i "%PHASE%"=="WinPE" goto winpe
if /i "%PHASE%"=="Windows" goto windows
exit /b 1

:winpe
set "TRUST=W:\VitaScratch\VitaTrust"
if not exist "%TRUST%\" mkdir "%TRUST%"
copy /y "%HARDWARE%\VitaRotate.exe" "%TRUST%\VitaRotate.exe" >> "%LOG%" 2>&1 || exit /b 1
for %%c in (vita-hardware woa-rk3576) do call :trust-pe "%%c"
rem Loading drivers into WinPE is opt-in (winpe-drivers.tag at the root of
rem WINPE). The deployment does not need them, and the first Pro deployment's
rem WinPE stopped during staging after loading new drivers there.
if not exist "%MEDIA%\winpe-drivers.tag" (
    echo Touch and I2C stay unloaded in WinPE; winpe-drivers.tag opts in. >> "%LOG%"
    exit /b 0
)
drvload "%HARDWARE%\Drivers\rk3xi2c\rk3xi2c.inf" >> "%LOG%" 2>&1
echo WinPE I2C load returned %errorlevel%. >> "%LOG%"
drvload "%HARDWARE%\Drivers\vitarmi\vitarmi.inf" >> "%LOG%" 2>&1
echo WinPE touchscreen load returned %errorlevel%. >> "%LOG%"
exit /b 0

:windows
if not exist W:\VitaTools\Certs mkdir W:\VitaTools\Certs
copy /y "%HARDWARE%\Certs\*.cer" W:\VitaTools\Certs\ >> "%LOG%" 2>&1
for /d %%d in ("%HARDWARE%\Drivers\*") do (
    if not exist "W:\VitaTools\Drivers\%%~nxd\" mkdir "W:\VitaTools\Drivers\%%~nxd"
    copy /y "%%~fd\*.*" "W:\VitaTools\Drivers\%%~nxd\" >> "%LOG%" 2>&1
)
rem The SD card and GPIO drivers lead the list; deploy-vita-sd.cmd checks
rem afterwards that the SD host driver's service is in the image.
set "DRIVERS=dwcmshc rk3xgpio rk3xi2c rk3xspi pl330dma rk3xi2sbus rk3xsaradc es8323 csaudiork3x vitarmi vitapad vitaacc vitabatt vitausbc rtw89win rtkh5bt rk806pwrkey rknpu vdpu383 rk3576-null malivop vitacpufreq HalExtRk3576Timer"
set /a N=0
set /a TOTAL=0
for %%p in (%DRIVERS%) do set /a TOTAL+=1
rem One DISM pass for all of them (r13+): each /Add-Driver call opens and
rem closes the Windows image again, which cost most of the staging time with
rem one call per driver. If the pass reports any error, every driver is
rem staged once more on its own, as before, so one bad package costs only time.
set "DSET=W:\VitaScratch\DriverSet"
if exist "%DSET%\" rmdir /s /q "%DSET%" >> "%LOG%" 2>&1
for %%p in (%DRIVERS%) do xcopy /e /i /y /q "%HARDWARE%\Drivers\%%p" "%DSET%\%%p" >> "%LOG%" 2>&1
echo [%TIME:~0,8%]   %TOTAL% drivers in one pass ^(about 2 minutes, no output meanwhile^)
dism /English /ScratchDir:W:\VitaScratch /Image:W:\ /Add-Driver /Driver:"%DSET%" /Recurse /ForceUnsigned > "W:\VitaScratch\drivers.log" 2>&1
set "RC=%errorlevel%"
type "W:\VitaScratch\drivers.log" >> "%LOG%"
set "OK=0"
for /f %%c in ('type "W:\VitaScratch\drivers.log" ^| find /c "successfully installed"') do set "OK=%%c"
echo One-pass driver staging returned %RC% ^(%OK% of %TOTAL% installed^). >> "%LOG%"
echo [%TIME:~0,8%]   %OK% of %TOTAL% drivers staged
if not "%RC%"=="0" (
    echo [%TIME:~0,8%]   The pass reported an error; staging each driver on its own
    for %%p in (%DRIVERS%) do call :stage "%%p"
)
rmdir /s /q "%DSET%" >> "%LOG%" 2>&1

copy /y "%HARDWARE%\VitaHardwareSetup.cmd" W:\VitaTools\VitaHardwareSetup.cmd >> "%LOG%" 2>&1 || exit /b 1
if not exist W:\Windows\Panther mkdir W:\Windows\Panther
if not exist W:\Windows\Panther\unattend.xml copy /y "%HARDWARE%\unattend.xml" W:\Windows\Panther\unattend.xml >> "%LOG%" 2>&1

call :services
exit /b 0

:trust-pe
copy /y "%HARDWARE%\Certs\%~1.cer" "%TRUST%\mali-display.cer" >> "%LOG%" 2>&1 || exit /b 1
start "" /wait "%TRUST%\VitaRotate.exe" /trust-pe
echo WinPE certificate import for %~1 returned %errorlevel%. >> "%LOG%"
exit /b 0

:stage
set /a N+=1
echo [%TIME:~0,8%]   Driver %N% of %TOTAL%: %~1
dism /English /ScratchDir:W:\VitaScratch /Image:W:\ /Add-Driver /Driver:"%HARDWARE%\Drivers\%~1\%~1.inf" /ForceUnsigned >> "%LOG%" 2>&1
set "RC=%errorlevel%"
echo Windows driver staging for %~1 returned %RC%. >> "%LOG%"
rem Windows setup installs C:\VitaTools\Drivers again at first boot
rem (VitaHardwareSetup.cmd), so a driver that fails here gets a second try.
if not "%RC%"=="0" echo              %~1 did not stage ^(%RC%^); Windows setup retries it.
exit /b 0

rem The Mali boot guard installs from SetupComplete.cmd, after setup, when
rem the Task Scheduler is running.
:maliguard
if not exist W:\VitaTools\MaliGuard mkdir W:\VitaTools\MaliGuard
copy /y "%HARDWARE%\MaliGuard\*.ps1" W:\VitaTools\MaliGuard\ >> "%LOG%" 2>&1 || exit /b 1
if not exist W:\Windows\Setup\Scripts mkdir W:\Windows\Setup\Scripts
if exist W:\Windows\Setup\Scripts\SetupComplete.cmd (
    echo SetupComplete.cmd already exists; Mali guard not scheduled. >> "%LOG%"
    exit /b 1
)
copy /y "%HARDWARE%\MaliGuard\SetupComplete.cmd" W:\Windows\Setup\Scripts\SetupComplete.cmd >> "%LOG%" 2>&1 || exit /b 1
echo Mali guard staged for SetupComplete. >> "%LOG%"
exit /b 0

rem Wi-Fi recovery service: VitaWiFiRetry restarts the RTL8852BE once after
rem a matching Code 10 startup failure. The USB-C port (charger watchdog,
rem PD, DisplayPort) is the vitausbc driver's, staged with the others; the
rem old VitaUsbCPower service did the same polling and is not installed.
:services
echo [%TIME:~0,8%]   Wi-Fi recovery service
copy /y "%HARDWARE%\Services\VitaWiFiRetry.exe" W:\Windows\System32\VitaWiFiRetry.exe >> "%LOG%" 2>&1 || exit /b 1
reg load HKLM\VitaStageSys W:\Windows\System32\config\SYSTEM >> "%LOG%" 2>&1 || exit /b 1
set "CS="
for /f "tokens=3" %%v in ('reg query HKLM\VitaStageSys\Select /v Current ^| find "REG_DWORD"') do set /a CS=%%v
if not defined CS goto services-unload
set "CS=00%CS%"
set "SVC=HKLM\VitaStageSys\ControlSet%CS:~-3%\Services"
set "R=%SVC%\VitaWiFiRetry"
reg add "%R%" /v ImagePath /t REG_EXPAND_SZ /d "%%SystemRoot%%\System32\VitaWiFiRetry.exe" /f >> "%LOG%" 2>&1
reg add "%R%" /v ObjectName /t REG_SZ /d LocalSystem /f >> "%LOG%" 2>&1
reg add "%R%" /v DisplayName /t REG_SZ /d "Vita Pro Wi-Fi startup recovery" /f >> "%LOG%" 2>&1
reg add "%R%" /v Type /t REG_DWORD /d 16 /f >> "%LOG%" 2>&1
reg add "%R%" /v ErrorControl /t REG_DWORD /d 1 /f >> "%LOG%" 2>&1
reg add "%R%" /v DelayedAutoStart /t REG_DWORD /d 1 /f >> "%LOG%" 2>&1
reg add "%R%" /v Start /t REG_DWORD /d 2 /f >> "%LOG%" 2>&1
reg query "%R%" >> "%LOG%" 2>&1
:services-unload
reg unload HKLM\VitaStageSys >> "%LOG%" 2>&1
if not defined CS exit /b 1
echo Wi-Fi recovery service staged. >> "%LOG%"
exit /b 0
