@echo off
rem RG Vita Pro deployment image r4. Windows runs this once as SYSTEM at the
rem end of setup, before the first sign-in screen; the screen shows "Just a
rem moment" for about 5 to 10 minutes while it installs the apps and settings.
rem See C:\VitaTools\Setup\Vita-FirstSetup.ps1 and its log FirstSetup.log.
set "S=%SystemDrive%\VitaTools\Setup"
if not exist "%S%\Vita-FirstSetup.ps1" exit /b 0
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "%S%\Vita-FirstSetup.ps1" >> "%S%\SetupComplete.log" 2>&1
exit /b 0
