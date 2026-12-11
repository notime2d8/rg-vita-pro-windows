@echo off
rem Run as administrator. Gives x64 and 32-bit programs back to Windows' own
rem emulator and removes FEX's files from System32. Close emulated programs
rem first: a file still in use stays until the next restart.
setlocal
set "SYS=%SystemRoot%\System32"
set "WOW=HKLM\Software\Microsoft\Wow64"
set "LOG=%~dp0fex.log"
echo [%DATE% %TIME%] disable >> "%LOG%"
reg delete "%WOW%\amd64" /f >> "%LOG%" 2>&1
reg add "%WOW%\x86" /ve /t REG_SZ /d xtajit.dll /f >> "%LOG%" 2>&1
reg delete "HKLM\Software\FEX-Emu" /v EarlyLog /f >nul 2>&1
for %%F in (libarm64ecfex.dll libarm64ecfex.pdb libwow64fex.dll libwow64fex.pdb) do if exist "%SYS%\%%F" del /f "%SYS%\%%F" >> "%LOG%" 2>&1
echo Windows' own emulator is back for programs started from now on.
if /i not "%~1"=="quiet" pause
