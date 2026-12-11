@echo off
setlocal
set "TOOLS=%SystemDrive%\VitaTools"
set "LOG=%SystemRoot%\Temp\VitaHardware.log"
for %%c in ("%TOOLS%\Certs\*.cer") do (
    certutil -f -addstore Root "%%~fc" >> "%LOG%" 2>&1
    certutil -f -addstore TrustedPublisher "%%~fc" >> "%LOG%" 2>&1
)
pnputil /add-driver "%TOOLS%\Drivers\*.inf" /subdirs /install >> "%LOG%" 2>&1
exit /b 0
