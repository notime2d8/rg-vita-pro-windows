@echo off
setlocal enabledelayedexpansion
set "MEDIA=%~d0"
rem Landscape from here on: the basic display rotates like the Windows setup
rem screen (BasicDisplay.reg), no Mali needed. VitaRotate tries 5 times and
rem leaves an external display alone; norotate.tag at the root skips it.
rem Then the script runs again in a new, larger console (10x18 font, 120x40),
rem which stays open at a prompt if the deployment stops.
if /i not "%~1"=="console" (
    set "VITAROTATE=skipped"
    if not exist "%MEDIA%\norotate.tag" if exist "%MEDIA%\VitaHardware\VitaRotate.exe" (
        start "" /wait "%MEDIA%\VitaHardware\VitaRotate.exe" /once
        set "VITAROTATE=!errorlevel!"
    )
    reg add HKCU\Console /v FaceName /t REG_SZ /d Terminal /f >nul 2>&1
    reg add HKCU\Console /v FontFamily /t REG_DWORD /d 0x30 /f >nul 2>&1
    reg add HKCU\Console /v FontSize /t REG_DWORD /d 0x0012000a /f >nul 2>&1
    reg add HKCU\Console /v WindowSize /t REG_DWORD /d 0x00280078 /f >nul 2>&1
    reg add HKCU\Console /v ScreenBufferSize /t REG_DWORD /d 0x012c0078 /f >nul 2>&1
    start "Vita Pro setup" cmd /k ""%~f0" console"
    exit /b 0
)
set "LOG=%~dp0deploy.log"
if exist "%LOG%" copy /y "%LOG%" "%~dp0deploy-previous.log" >nul
echo Vita Pro SD deployment > "%LOG%"
echo WinPE basic display rotation returned %VITAROTATE%. >> "%LOG%"
if not exist "%MEDIA%\VITAPE.TAG" goto :fail
if not exist "%MEDIA%\woa-drivers\dwcmshc\dwcmshc.inf" goto :fail
if not exist "%MEDIA%\woa-drivers\rk3xgpio\rk3xgpio.inf" goto :fail
if exist S:\ goto :fail
if exist W:\ goto :fail

rem The target is the card WinPE started from: the disk that holds this
rem script's partition (%MEDIA%). A second card (the other slot) is left alone.
rem WinPE has no findstr, so the line is picked with find.
set "DISK="
set "LINE="
for /f "delims=" %%l in ('wmic path Win32_LogicalDiskToPartition get Antecedent^,Dependent ^| find "%MEDIA%"') do set "LINE=%%l"
if defined LINE for /f "tokens=2 delims=#," %%n in ("!LINE!") do set "DISK=%%n"
if not defined DISK (
    call :say "Could not tell which disk holds %MEDIA%. Take the card out of the second slot, then start again."
    goto :fail
)
set "ISSD="
for /f "tokens=2 delims==" %%i in ('wmic diskdrive where "PNPDeviceID like 'SD\\%%'" get Index /value ^| find "="') do (
    for %%j in (%%i) do if "%%j"=="%DISK%" set "ISSD=1"
)
if not defined ISSD (
    call :say "Disk %DISK% holding %MEDIA% is not a microSD card. Take the card out of the second slot, then start again."
    goto :fail
)

set "DP=%TEMP%\vitapro-diskpart.txt"
(
    echo select disk %DISK%
    echo select partition 2
    echo assign letter=S
    echo select partition 4
    echo assign letter=W
) > "%DP%"
call :say "Assigning the microSD partitions (disk %DISK%)."
diskpart /s "%DP%" >> "%LOG%" 2>&1 || goto :fail
if not exist S:\VITAESP.TAG goto :fail
if not exist W:\VITAWINDOWS.tag goto :fail
rem r5: Windows can be applied to the card on the build PC already
rem (VitaPreApplied.tag next to it); then there is no install.wim and this
rem deployment only stages drivers, apps and settings (about 10 minutes).
set "PREAPPLIED="
if exist W:\VitaPreApplied.tag if exist W:\Windows\System32\config\SYSTEM set "PREAPPLIED=1"
if not defined PREAPPLIED if not exist W:\install.wim goto :fail
rem VitaResetSetup.tag (at the root of WINPE) asks for the repair below
rem instead of a deployment: for a card whose Windows setup was interrupted.
if exist "%MEDIA%\VitaResetSetup.tag" goto :resetsetup
rem VitaStaged.tag (root of WINPE) is written once steps 1-5 are done, so a
rem deployment that stopped at the boot files goes straight back to step 6.
if exist "%MEDIA%\VitaStaged.tag" (
    call :say "Drivers, apps and settings are already staged; going on with the boot files."
    goto :bootfiles
)
if defined PREAPPLIED (
    call :say "Windows was unpacked on the PC; staging drivers, apps and settings (about 10 minutes)."
    if not exist W:\VitaScratch mkdir W:\VitaScratch >> "%LOG%" 2>&1
    goto :staging
)
rem VitaApplied.tag records that the Windows image was applied completely.
rem If WinPE stopped after that (a crash or a power loss while staging), the
rem next WinPE boot resumes with the staging instead of refusing.
if exist W:\Windows\System32\config\SYSTEM (
    if exist "%MEDIA%\VitaApplied.tag" goto :resume
    goto :fail
)

mkdir W:\VitaScratch >> "%LOG%" 2>&1 || goto :fail

call :say "Preparing the graphics package and certificates (about 2 minutes)."
call "%MEDIA%\VitaDisplay\EnableSetupDisplay.cmd" "%MEDIA%" WinPE
call "%MEDIA%\VitaHardware\StageHardware.cmd" "%MEDIA%" WinPE

call :say "Applying Windows 11 Home to the microSD (25 to 45 minutes)."
dism /English /ScratchDir:W:\VitaScratch /LogPath:"%~dp0dism-apply.log" /Apply-Image /ImageFile:W:\install.wim /Index:1 /ApplyDir:W:\ /Compact || goto :fail
> "%MEDIA%\VitaApplied.tag" echo Windows image applied %DATE% %TIME%
goto :staging

:resume
call :say "Windows is already applied; resuming the hardware staging."
if not exist W:\VitaScratch mkdir W:\VitaScratch >> "%LOG%" 2>&1

:staging
rem Every step below prints a timestamped line, so a long DISM call shows as
rem the last line's time standing still rather than an empty window.
echo.
echo Staging drivers, apps and settings into Windows: about 6 minutes. Each driver can take up to
echo a minute with no new output; the times show when each step started.
echo.
rem r6b: the SD host driver is dwcmshc 9.99.0.6 (UHS-I SDR104 at 1.8 V, TF2 hot swap
rem fix), tested on the 64 GB card on December 2, 2026; its INF carries SdCmdFlags.
call :say "Step 1 of 6: SD card (fast SDR104 mode) and GPIO drivers."
for %%p in (dwcmshc rk3xgpio) do (
    call :say "  %%p"
    dism /English /ScratchDir:W:\VitaScratch /Image:W:\ /Add-Driver /Driver:"%MEDIA%\VitaHardware\Drivers\%%p\%%p.inf" /ForceUnsigned >> "%LOG%" 2>&1 || goto :fail
)

call :say "Step 2 of 6: graphics driver."
call "%MEDIA%\VitaDisplay\EnableSetupDisplay.cmd" "%MEDIA%" Windows
call :say "Step 3 of 6: hardware drivers and services."
call "%MEDIA%\VitaHardware\StageHardware.cmd" "%MEDIA%" Windows

if not exist W:\VitaTools mkdir W:\VitaTools >> "%LOG%" 2>&1
copy /y "%MEDIA%\VitaTools\Get-VitaBattery.ps1" W:\VitaTools\ >> "%LOG%" 2>&1
rem Every script at the root of VitaTools: Enable-VitaMali.cmd,
rem Reset-WiFiGuard.cmd and whatever a later build adds.
copy /y "%MEDIA%\VitaTools\*.cmd" W:\VitaTools\ >> "%LOG%" 2>&1
if exist "%MEDIA%\VitaTools\RemoteAccess\" xcopy /e /i /y "%MEDIA%\VitaTools\RemoteAccess" W:\VitaTools\RemoteAccess >> "%LOG%" 2>&1
if exist "%MEDIA%\VitaTools\Tune\" xcopy /e /i /y "%MEDIA%\VitaTools\Tune" W:\VitaTools\Tune >> "%LOG%" 2>&1

rem r4: the apps package (VitaApps.wim, next to install.wim on the Windows
rem partition) goes to C:\VitaTools\Setup; SetupComplete.cmd runs its
rem first-start setup at the end of Windows setup.
call :say "Step 4 of 6: apps package and first-start setup."
if not exist W:\VitaTools\Setup\Vita-FirstSetup.ps1 (
    if not exist W:\VitaApps.wim goto :fail
    if not exist W:\VitaTools\Setup mkdir W:\VitaTools\Setup >> "%LOG%" 2>&1
    dism /English /ScratchDir:W:\VitaScratch /Apply-Image /ImageFile:W:\VitaApps.wim /Index:1 /ApplyDir:W:\VitaTools\Setup >> "%LOG%" 2>&1 || goto :fail
)
if not exist W:\VitaTools\Setup\Vita-FirstSetup.ps1 goto :fail
rem The WINPE copy of Vita-FirstLogon.ps1 (from the tree) over the apps
rem package's, so the first-run display hold (step 5) always comes with the
rem script that ends it.
if exist "%MEDIA%\VitaTools\Setup\Vita-FirstLogon.ps1" copy /y "%MEDIA%\VitaTools\Setup\Vita-FirstLogon.ps1" W:\VitaTools\Setup\Vita-FirstLogon.ps1 >> "%LOG%" 2>&1
rem build.sh --wifi-profile: the profile goes to C: for the first sign-in, which
rem adds it and deletes it there. It holds the Wi-Fi password, so the copy on
rem this partition is deleted once it is on C:.
if exist "%MEDIA%\VitaTools\Setup\WiFi\" (
    xcopy /e /i /y "%MEDIA%\VitaTools\Setup\WiFi" W:\VitaTools\Setup\WiFi >> "%LOG%" 2>&1 && rmdir /s /q "%MEDIA%\VitaTools\Setup\WiFi" >> "%LOG%" 2>&1
)
if not exist W:\Windows\Setup\Scripts mkdir W:\Windows\Setup\Scripts >> "%LOG%" 2>&1
copy /y W:\VitaTools\Setup\SetupComplete.cmd W:\Windows\Setup\Scripts\SetupComplete.cmd >> "%LOG%" 2>&1 || goto :fail
copy /y W:\VitaTools\Setup\README.txt W:\VitaTools\README.txt >> "%LOG%" 2>&1
if exist W:\VitaApps.wim del W:\VitaApps.wim >> "%LOG%" 2>&1
rem Built-in apps the Vita does without (ads, trials, phone, camera and
rem similar; VitaHardware\RemoveApps.txt lists them by package family),
rem removed from the offline image so no new account gets them.
if exist "%MEDIA%\VitaHardware\RemoveApps.txt" call :removeapps

call :say "Step 5 of 6: boot and setup settings."
reg load HKLM\VITASYS W:\Windows\System32\config\SYSTEM >> "%LOG%" 2>&1 || goto :fail
set "CS="
for /f "tokens=3" %%v in ('reg query HKLM\VITASYS\Select /v Current ^| find "Current"') do set /a CS=%%v
if not defined CS goto :unloadfail
set "CS=00%CS%"
set "SYS=HKLM\VITASYS\ControlSet%CS:~-3%"
for %%s in (dwcmshc sdstor) do (
    reg query "%SYS%\Services\%%s" >> "%LOG%" 2>&1 || goto :unloadfail
    reg add "%SYS%\Services\%%s" /v Start /t REG_DWORD /d 0 /f >> "%LOG%" 2>&1 || goto :unloadfail
    reg query "%SYS%\Services\%%s\StartOverride" /v 0 >nul 2>&1
    if not errorlevel 1 (
        reg add "%SYS%\Services\%%s\StartOverride" /v 0 /t REG_DWORD /d 0 /f >> "%LOG%" 2>&1 || goto :unloadfail
    )
)
rem Without these two values sdport refuses every card command and Windows
rem stops with 0x7B (November 30, 2026). The INF writes them; put them back
rem from its tables if DISM left them out, as Install-Dwcmshc-Offline-WinPE.cmd does.
reg query "%SYS%\Services\dwcmshc\Parameters" /v SdCmdFlags >nul 2>&1 || reg add "%SYS%\Services\dwcmshc\Parameters" /v SdCmdFlags /t REG_BINARY /d 05010601081109190a190d111001110112011701180519051a011b011c012005210526052a0134023502370138012201230524012501 /f >> "%LOG%" 2>&1 || goto :unloadfail
reg query "%SYS%\Services\dwcmshc\Parameters" /v SdAppCmdFlags >nul 2>&1 || reg add "%SYS%\Services\dwcmshc\Parameters" /v SdAppCmdFlags /t REG_BINARY /d 06010d01160117013301120119011a0126012b012c012d012e012f0130013101 /f >> "%LOG%" 2>&1 || goto :unloadfail
reg query "%SYS%\Services\dwcmshc\Parameters" >> "%LOG%" 2>&1
rem Mali stays off through Windows setup because EnableSetupDisplay.cmd keeps
rem it out of the driver store. Nothing is set here: a fresh image has no
rem maliwddm service key, and Windows writes Start=3 when it installs the
rem device.
rem The firmware keeps the real-time clock in UTC (as the working card has it
rem set); without this Windows reads it as local time and the clock is off by
rem the time zone's offset (r5b, December 3, 2026: six hours).
reg add "%SYS%\Control\TimeZoneInformation" /v RealTimeIsUniversal /t REG_DWORD /d 1 /f >> "%LOG%" 2>&1 || goto :unloadfail
reg add "%SYS%\Control\Power" /v HibernateEnabled /t REG_DWORD /d 0 /f >> "%LOG%" 2>&1 || goto :unloadfail
reg add "%SYS%\Control\Session Manager\Power" /v HiberbootEnabled /t REG_DWORD /d 0 /f >> "%LOG%" 2>&1 || goto :unloadfail
rem Fewer small writes to the SD card, whose random 4K writes are its slowest
rem operation (see the 2026-11-30 debloat survey, A7 A14 B5). These are
rem tuning only: a failure is logged and the deployment carries on.
rem   Last-access times off (fsutil disablelastaccess 1 = user-managed, off):
rem   by default NTFS writes a timestamp back for files that are read.
rem   8.3 short names off for files created from now on.
rem   Search indexer and telemetry services off (Start=4, disabled).
call :say "  SD card write savings: last-access times, short names, indexer, telemetry."
reg add "%SYS%\Control\FileSystem" /v NtfsDisableLastAccessUpdate /t REG_DWORD /d 0x80000001 /f >> "%LOG%" 2>&1 || echo NtfsDisableLastAccessUpdate not set. >> "%LOG%"
reg add "%SYS%\Control\FileSystem" /v NtfsDisable8dot3NameCreation /t REG_DWORD /d 1 /f >> "%LOG%" 2>&1 || echo NtfsDisable8dot3NameCreation not set. >> "%LOG%"
for %%s in (WSearch DiagTrack) do (
    reg query "%SYS%\Services\%%s" /v Start >nul 2>&1
    if errorlevel 1 (
        echo Service %%s not in the image; nothing to turn off. >> "%LOG%"
    ) else (
        reg add "%SYS%\Services\%%s" /v Start /t REG_DWORD /d 4 /f >> "%LOG%" 2>&1 || echo Service %%s Start not set. >> "%LOG%"
    )
)
rem r6: Windows setup on the basic display in landscape (flipped), as the
rem owner set it by hand on r5b; the key is the same on every Vita (same panel
rem and firmware). The file names ControlSet001, so only then.
if "%CS%"=="001" if exist "%MEDIA%\VitaTools\Setup\BasicDisplay.reg" (
    call :say "  Setup screen in landscape on the basic display."
    reg import "%MEDIA%\VitaTools\Setup\BasicDisplay.reg" >> "%LOG%" 2>&1 || echo BasicDisplay.reg not imported. >> "%LOG%"
)
reg unload HKLM\VITASYS >> "%LOG%" 2>&1 || goto :fail

reg load HKLM\VITASOFT W:\Windows\System32\config\SOFTWARE >> "%LOG%" 2>&1 || goto :fail
reg add HKLM\VITASOFT\Microsoft\Windows\CurrentVersion\OOBE /v BypassNRO /t REG_DWORD /d 1 /f >> "%LOG%" 2>&1
rem Reserved storage off: Windows holds back about 5 GB of C: for updates
rem otherwise. ShippedWithReserves=0 only works before the first boot.
call :say "  Reserved storage off (about 5 GB more free space)."
reg add HKLM\VITASOFT\Microsoft\Windows\CurrentVersion\ReserveManager /v ShippedWithReserves /t REG_DWORD /d 0 /f >> "%LOG%" 2>&1 || echo ShippedWithReserves not set. >> "%LOG%"
rem OneDrive off (r6b, December 2, 2026): the policy "Prevent the usage of
rem OneDrive for file storage" keeps it from running. It stays in Windows;
rem Set-VitaDefaults.ps1 does the same again at the first start.
call :say "  OneDrive off (stays in Windows; no start at sign-in)."
reg add HKLM\VITASOFT\Policies\Microsoft\Windows\OneDrive /v DisableFileSyncNGSC /t REG_DWORD /d 1 /f >> "%LOG%" 2>&1 || echo DisableFileSyncNGSC not set. >> "%LOG%"
call :displayhold || echo First-run display hold not complete. >> "%LOG%"
reg unload HKLM\VITASOFT >> "%LOG%" 2>&1 || goto :fail
rem The Default profile starts OneDriveSetup at each new account's first
rem sign-in, which sets OneDrive up and starts it; take that entry out.
rem Tuning only: a failed load is logged and the deployment carries on.
reg load HKLM\VITADEF W:\Users\Default\NTUSER.DAT >> "%LOG%" 2>&1
if errorlevel 1 (
    echo Default profile not loaded; OneDrive start entries left. >> "%LOG%"
) else (
    for %%v in (OneDriveSetup OneDrive) do (
        reg query "HKLM\VITADEF\Software\Microsoft\Windows\CurrentVersion\Run" /v %%v >nul 2>&1
        if not errorlevel 1 reg delete "HKLM\VITADEF\Software\Microsoft\Windows\CurrentVersion\Run" /v %%v /f >> "%LOG%" 2>&1
    )
    rem Taskbar defaults for new accounts: icons on the left, virtual
    rem touchpad button always shown, no search box; Start still searches.
    call :say "  Taskbar: left aligned, touchpad button shown, search box hidden."
    reg add "HKLM\VITADEF\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v TaskbarAl /t REG_DWORD /d 0 /f >> "%LOG%" 2>&1 || echo TaskbarAl not set. >> "%LOG%"
    reg add "HKLM\VITADEF\Software\Microsoft\Touchpad\Status" /v Enabled /t REG_DWORD /d 1 /f >> "%LOG%" 2>&1 || echo Touchpad button not set. >> "%LOG%"
    reg add "HKLM\VITADEF\Software\Microsoft\Windows\CurrentVersion\Search" /v SearchboxTaskbarMode /t REG_DWORD /d 0 /f >> "%LOG%" 2>&1 || echo SearchboxTaskbarMode not set. >> "%LOG%"
    reg unload HKLM\VITADEF >> "%LOG%" 2>&1 || goto :fail
)

> "%MEDIA%\VitaStaged.tag" echo Steps 1-5 done %DATE% %TIME%

:bootfiles
call :say "Step 6 of 6: Windows boot files."
rem r5 (December 2, 2026): on the first card with Windows unpacked on the PC,
rem bcdboot stopped with only "Failure when attempting to copy boot files"
rem and wrote nothing to S:. /v logs its reason; if it still refuses, the
rem boot files and BCD are set up by hand below.
bcdboot W:\Windows /s S: /f UEFI /v >> "%LOG%" 2>&1 && goto :bcdset
call :say "  bcdboot refused; setting up the boot files by hand."
call :manualboot || goto :fail
:bcdset
bcdedit /store S:\EFI\Microsoft\Boot\BCD /set {default} testsigning on >> "%LOG%" 2>&1 || goto :fail
if not exist S:\EFI\Boot\bootaa64.efi (
    if not exist S:\EFI\Boot mkdir S:\EFI\Boot
    copy /y S:\EFI\Microsoft\Boot\bootmgfw.efi S:\EFI\Boot\bootaa64.efi >> "%LOG%" 2>&1 || goto :fail
)
if not exist S:\EFI\Boot\bootaa64.efi goto :fail
ren "%MEDIA%\EFI\Boot\bootaa64.efi" bootaa64.winpe >> "%LOG%" 2>&1 || goto :fail
if exist "%MEDIA%\VitaApplied.tag" del "%MEDIA%\VitaApplied.tag" >> "%LOG%" 2>&1
if exist "%MEDIA%\VitaStaged.tag" del "%MEDIA%\VitaStaged.tag" >> "%LOG%" 2>&1
echo Windows boot files are ready. >> "%LOG%"
echo.
call :say "Done. Windows boot files are ready."
echo Choose Windows Boot Manager from UEFI if the card presents multiple options.
rem WinPE caches writes to the WINPE FAT volume. Holding the power button
rem right after "Done" once lost the boot-file rename above, so the next boot
rem started WinPE again and stopped. wpeutil reboot writes everything out
rem first, like wpeutil shutdown did, and goes straight on to Windows setup.
echo The Vita restarts by itself in 30 seconds and Windows setup starts.
echo Don't hold the power button.
ping -n 31 127.0.0.1 >nul
wpeutil reboot
exit /b 0

rem The steps bcdboot takes, done one by one: the boot manager files from the
rem Windows partition to S:\EFI\Microsoft\Boot, then a new BCD with the boot
rem manager on S: and one Windows entry on W:.
:manualboot
echo --- S: before the manual boot setup >> "%LOG%"
dir /s /a S:\ >> "%LOG%" 2>&1
set "MB=S:\EFI\Microsoft\Boot"
if not exist "%MB%" mkdir "%MB%" >> "%LOG%" 2>&1 || exit /b 1
xcopy /e /i /y /h W:\Windows\Boot\EFI "%MB%" >> "%LOG%" 2>&1 || exit /b 1
xcopy /e /i /y /h W:\Windows\Boot\Fonts "%MB%\Fonts" >> "%LOG%" 2>&1 || exit /b 1
xcopy /e /i /y /h W:\Windows\Boot\Resources "%MB%\Resources" >> "%LOG%" 2>&1
if not exist "%MB%\bootmgfw.efi" exit /b 1
set "BCD=%MB%\BCD"
if exist "%BCD%" del /f /a "%BCD%" >> "%LOG%" 2>&1
bcdedit /createstore "%BCD%" >> "%LOG%" 2>&1 || exit /b 1
bcdedit /store "%BCD%" /create {bootmgr} /d "Windows Boot Manager" >> "%LOG%" 2>&1 || exit /b 1
bcdedit /store "%BCD%" /set {bootmgr} device partition=S: >> "%LOG%" 2>&1 || exit /b 1
bcdedit /store "%BCD%" /set {bootmgr} path \EFI\Microsoft\Boot\bootmgfw.efi >> "%LOG%" 2>&1 || exit /b 1
bcdedit /store "%BCD%" /set {bootmgr} locale en-US >> "%LOG%" 2>&1
bcdedit /store "%BCD%" /timeout 0 >> "%LOG%" 2>&1
set "OS="
for /f "tokens=2 delims={}" %%g in ('bcdedit /store "%BCD%" /create /d "Windows 11" /application osloader') do set "OS={%%g}"
if not defined OS exit /b 1
echo Windows entry %OS% >> "%LOG%"
bcdedit /store "%BCD%" /set %OS% device partition=W: >> "%LOG%" 2>&1 || exit /b 1
bcdedit /store "%BCD%" /set %OS% osdevice partition=W: >> "%LOG%" 2>&1 || exit /b 1
bcdedit /store "%BCD%" /set %OS% path \Windows\system32\winload.efi >> "%LOG%" 2>&1 || exit /b 1
bcdedit /store "%BCD%" /set %OS% systemroot \Windows >> "%LOG%" 2>&1 || exit /b 1
bcdedit /store "%BCD%" /set %OS% locale en-US >> "%LOG%" 2>&1
bcdedit /store "%BCD%" /set %OS% nx OptIn >> "%LOG%" 2>&1
bcdedit /store "%BCD%" /set %OS% bootmenupolicy Standard >> "%LOG%" 2>&1
bcdedit /store "%BCD%" /set %OS% recoveryenabled No >> "%LOG%" 2>&1
bcdedit /store "%BCD%" /displayorder %OS% >> "%LOG%" 2>&1 || exit /b 1
bcdedit /store "%BCD%" /default %OS% >> "%LOG%" 2>&1 || exit /b 1
bcdedit /store "%BCD%" /enum all >> "%LOG%" 2>&1
exit /b 0

:removeapps
set "APPS=W:\VitaScratch\provisioned.txt"
dism /English /ScratchDir:W:\VitaScratch /Image:W:\ /Get-ProvisionedAppxPackages > "%APPS%" 2>> "%LOG%"
if errorlevel 1 (
    call :say "  Could not list the built-in apps; they stay."
    exit /b 0
)
set /a REMOVED=0
call :say "  Removing built-in ads, trials and extra apps (about 2 minutes)."
rem WinPE has no findstr.exe, so the lines and names are matched in cmd itself.
for /f "usebackq tokens=1,* delims=:" %%a in ("%APPS%") do if "%%a"=="PackageName " call :removeapp %%b
call :say "  %REMOVED% built-in apps removed."
exit /b 0

:removeapp
set "PKG=%~1"
for /f "usebackq eol=# delims=" %%n in ("%MEDIA%\VitaHardware\RemoveApps.txt") do (
    call :removeif "%%n"
)
exit /b 0

rem Removes %PKG% when it starts with the family name %1 and "_".
:removeif
set "TAIL="
call set "TAIL=%%PKG:*%~1_=%%"
if /i not "%~1_%TAIL%"=="%PKG%" exit /b 0
dism /English /ScratchDir:W:\VitaScratch /Image:W:\ /Remove-ProvisionedAppxPackage /PackageName:%PKG% >> "%LOG%" 2>&1 && set /a REMOVED+=1
exit /b 0

:unloadfail
reg unload HKLM\VITASYS >> "%LOG%" 2>&1
:fail
echo Deployment stopped. See %LOG%.
echo Deployment stopped. >> "%LOG%"
exit /b 1

rem Repair for an interrupted Windows setup ("The computer restarted
rem unexpectedly" or "Windows could not complete the installation"). Setup
rem marks ChildCompletion\setup.exe = 1 when it starts and 3 when it ends, and
rem refuses to run again while it reads 1. The value does not exist in a
rem fresh image, so deleting it makes the next boot run setup (specialize and
rem OOBE) from the start. The hive is loaded with reg.exe so Windows replays
rem its transaction logs; patching the file from Linux could be undone by
rem that replay. Mali is also set to Disabled (Start 4) so setup stays on the
rem basic display: HDMI went blank at "preparing devices" when Mali started
rem there on the spare card (November 29). C:\VitaTools\Enable-VitaMali.cmd
rem turns it back on at the desktop.
:resetsetup
call :say "Repair: resetting Windows setup to run again from the start."
rem Once Windows is installed the Vita boots Windows Boot Manager first, so
rem the repair is reached by renaming its two boot files to *.off on the PC;
rem put them back here.
if exist S:\EFI\Microsoft\Boot\bootmgfw.efi.off ren S:\EFI\Microsoft\Boot\bootmgfw.efi.off bootmgfw.efi >> "%LOG%" 2>&1
if exist S:\EFI\Boot\bootaa64.efi.off ren S:\EFI\Boot\bootaa64.efi.off bootaa64.efi >> "%LOG%" 2>&1
if not exist S:\EFI\Microsoft\Boot\bootmgfw.efi goto :fail
rem Mali out of the driver store, not only Start=4: with the setup reset,
rem Windows reinstalls devices and the INF writes Start=3 again (r5b,
rem December 3, 2026). Enable-VitaMali.cmd installs it at the desktop.
set "LASTOEM="
for /f "tokens=1,* delims=:" %%a in ('dism /English /Image:W:\ /Get-Drivers') do (
    set "K=%%a"
    set "V=%%b"
    if "!K:~0,14!"=="Published Name" set "LASTOEM=!V: =!"
    if "!K:~0,18!"=="Original File Name" if /i "!V: =!"=="maliwddm.inf" (
        call :say "Repair: removing Mali from the driver store (!LASTOEM!)."
        dism /English /Image:W:\ /Remove-Driver /Driver:!LASTOEM! >> "%LOG%" 2>&1
    )
)
rem Fixed first-start scripts (for example Vita-FirstLogon.ps1) go back in.
if exist "%MEDIA%\VitaTools\Setup\" copy /y "%MEDIA%\VitaTools\Setup\*.*" W:\VitaTools\Setup\ >> "%LOG%" 2>&1
reg load HKLM\VITASYS W:\Windows\System32\config\SYSTEM >> "%LOG%" 2>&1 || goto :fail
set "CS="
for /f "tokens=3" %%v in ('reg query HKLM\VITASYS\Select /v Current ^| find "Current"') do set /a CS=%%v
if not defined CS goto :unloadfail
set "CS=00%CS%"
set "SYS=HKLM\VITASYS\ControlSet%CS:~-3%"
reg query "HKLM\VITASYS\Setup\Status\ChildCompletion" >> "%LOG%" 2>&1
reg delete "HKLM\VITASYS\Setup\Status\ChildCompletion" /v setup.exe /f >> "%LOG%" 2>&1
reg query "%SYS%\Services\maliwddm" /v Start >> "%LOG%" 2>&1 && (
    call :say "Repair: Mali stays off until Enable-VitaMali.cmd at the desktop."
    reg add "%SYS%\Services\maliwddm" /v Start /t REG_DWORD /d 4 /f >> "%LOG%" 2>&1 || goto :unloadfail
)
reg unload HKLM\VITASYS >> "%LOG%" 2>&1 || goto :fail
reg load HKLM\VITASOFT W:\Windows\System32\config\SOFTWARE >> "%LOG%" 2>&1 || goto :fail
call :displayhold || echo First-run display hold not complete. >> "%LOG%"
reg unload HKLM\VITASOFT >> "%LOG%" 2>&1 || goto :fail
if not exist W:\VitaTools mkdir W:\VitaTools >> "%LOG%" 2>&1
rem Every script at the root of VitaTools: Enable-VitaMali.cmd,
rem Reset-WiFiGuard.cmd and whatever a later build adds.
copy /y "%MEDIA%\VitaTools\*.cmd" W:\VitaTools\ >> "%LOG%" 2>&1
if exist "%MEDIA%\VitaTools\RemoteAccess\" xcopy /e /i /y "%MEDIA%\VitaTools\RemoteAccess" W:\VitaTools\RemoteAccess >> "%LOG%" 2>&1
if exist "%MEDIA%\VitaTools\Tune\" xcopy /e /i /y "%MEDIA%\VitaTools\Tune" W:\VitaTools\Tune >> "%LOG%" 2>&1
del "%MEDIA%\VitaResetSetup.tag" >> "%LOG%" 2>&1
if exist "%MEDIA%\EFI\Boot\bootaa64.efi" ren "%MEDIA%\EFI\Boot\bootaa64.efi" bootaa64.winpe >> "%LOG%" 2>&1 || goto :fail
echo Setup reset. >> "%LOG%"
echo.
call :say "Repair done. Windows setup will run again from the start."
echo The Vita restarts by itself in 30 seconds and Windows setup starts.
echo Don't hold the power button.
ping -n 31 127.0.0.1 >nul
wpeutil reboot
exit /b 0

rem First-run display hold (December 8, 2026: the panel timed out during setup
rem and the Vita looked dead). The display-off and sleep timeouts (VIDEOIDLE
rem 3c0bc021..., STANDBYIDLE 29f6c1db...) are set to never, AC and DC, as power
rem policy values in the offline SOFTWARE hive (HKLM\VITASOFT, loaded by the
rem caller), so they hold from the first start and the plans' own daily values
rem (Set-VitaDefaults.ps1) are not touched. Vita-FirstLogon.ps1 deletes them
rem when its first sign-in work is done, or at the next sign-in (task
rem VitaDisplayHold, registered in specialize). Not set with a
rem Vita-FirstLogon.ps1 that cannot end it. The marker goes first, so a hold
rem that is only part set still gets ended.
:displayhold
find "Restore-DisplayTimeouts" W:\VitaTools\Setup\Vita-FirstLogon.ps1 >nul 2>&1 || (
    echo Vita-FirstLogon.ps1 cannot end a display hold; timeouts left as they are. >> "%LOG%"
    exit /b 0
)
call :say "  Display and sleep timeouts off until the first sign-in is done."
reg add HKLM\VITASOFT\VitaMali\FirstLogon /v DisplayHold /t REG_DWORD /d 1 /f >> "%LOG%" 2>&1 || exit /b 1
reg add HKLM\VITASOFT\VitaMali\FirstLogon /v DisplayHoldSignIns /t REG_DWORD /d 0 /f >> "%LOG%" 2>&1 || exit /b 1
for %%g in (3c0bc021-c8a8-4e07-a973-6b14cbcb2b7e 29f6c1db-86da-48c5-9fdb-f2b67b1f44da) do (
    reg add "HKLM\VITASOFT\Policies\Microsoft\Power\PowerSettings\%%g" /v ACSettingIndex /t REG_DWORD /d 0 /f >> "%LOG%" 2>&1 || exit /b 1
    reg add "HKLM\VITASOFT\Policies\Microsoft\Power\PowerSettings\%%g" /v DCSettingIndex /t REG_DWORD /d 0 /f >> "%LOG%" 2>&1 || exit /b 1
)
exit /b 0

rem Prints a step on screen and in deploy.log with the time it started.
:say
echo [%TIME:~0,8%] %~1
echo [%TIME:~0,8%] %~1 >> "%LOG%"
exit /b 0
