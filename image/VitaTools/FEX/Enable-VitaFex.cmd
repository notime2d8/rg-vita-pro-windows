@echo off
rem Run as administrator. Makes FEX the emulator for 64-bit Intel/AMD (x64)
rem programs in place of Windows' own, which on this Windows version has no
rem AVX/AVX2. Experimental: if x64 programs stop opening, run
rem Disable-VitaFex.cmd. Programs already running keep their emulator.
rem
rem   Enable-VitaFex.cmd          x64 programs only
rem   Enable-VitaFex.cmd x86      also 32-bit programs (FEX's own notes say
rem                               this can hang every 32-bit program)
rem   Enable-VitaFex.cmd trace    also write a start-up trace per process to
rem                               C:\VitaTools\FEX\logs\early-<pid>.log
setlocal
set "SRC=%~dp0"
set "SYS=%SystemRoot%\System32"
set "WOW=HKLM\Software\Microsoft\Wow64"
set "LOG=%~dp0fex.log"
set "X86=" & set "TRACE="
:args
if /i "%~1"=="x86" set "X86=1"
if /i "%~1"=="trace" set "TRACE=1"
if not "%~1"=="" (shift & goto :args)
echo [%DATE% %TIME%] enable x86=%X86% trace=%TRACE% >> "%LOG%"
if not exist "%SRC%logs" mkdir "%SRC%logs" >> "%LOG%" 2>&1
copy /y "%SRC%libarm64ecfex.dll" "%SYS%\" >> "%LOG%" 2>&1 || goto :fail
copy /y "%SRC%libarm64ecfex.pdb" "%SYS%\" >> "%LOG%" 2>&1
reg add "%WOW%\amd64" /ve /t REG_SZ /d libarm64ecfex.dll /f >> "%LOG%" 2>&1 || goto :fail
if defined X86 (
  copy /y "%SRC%libwow64fex.dll" "%SYS%\" >> "%LOG%" 2>&1 || goto :fail
  copy /y "%SRC%libwow64fex.pdb" "%SYS%\" >> "%LOG%" 2>&1
  reg add "%WOW%\x86" /ve /t REG_SZ /d libwow64fex.dll /f >> "%LOG%" 2>&1 || goto :fail
)
if defined TRACE (
  reg add "HKLM\Software\FEX-Emu" /v EarlyLog /t REG_DWORD /d 1 /f >> "%LOG%" 2>&1
) else (
  reg delete "HKLM\Software\FEX-Emu" /v EarlyLog /f >nul 2>&1
)
echo FEX is on for x64 programs started from now on.
if defined X86 echo FEX is on for 32-bit programs too.
if defined TRACE echo Start-up traces go to %SRC%logs
pause
exit /b 0
:fail
echo Failed. Run this as administrator. The log is %LOG%
call "%~dp0Disable-VitaFex.cmd" quiet
pause
exit /b 1
