# Installs DSperate (Nintendo DS emulator; our notime2d8/DSperate windows-arm64 build) to C:\Games\DSperate,
# with the DSperate Launcher (game list and every setting) as its Start menu entry and .nds files opening in it.
# Settings, saves and states go to %APPDATA%\DSperate; games go in C:\Games\DS (the launcher can change it).
param([Parameter(Mandatory)][string]$Zip, [string]$Dest = 'C:\Games\DSperate')
$ErrorActionPreference = 'Stop'
if (Get-Process dsperate -ErrorAction SilentlyContinue) { throw 'DSperate is running; close it first.' }
$tmp = Join-Path $env:TEMP ("dsperate-" + [guid]::NewGuid().ToString('N'))
Expand-Archive -Path $Zip -DestinationPath $tmp
$exe = Get-ChildItem $tmp -Recurse -Filter 'dsperate.exe' | Select-Object -First 1
if (-not $exe) { Remove-Item $tmp -Recurse -Force; throw 'dsperate.exe is not in the archive.' }
New-Item -ItemType Directory $Dest -Force | Out-Null
Copy-Item (Join-Path $exe.DirectoryName '*') $Dest -Recurse -Force
Remove-Item $tmp -Recurse -Force
$src = Split-Path -Parent $MyInvocation.MyCommand.Path
foreach ($f in 'DSperate-Launcher.ps1', 'DSperate-Launcher.vbs', 'dsperate-options.ini', 'DSperate.ico') {
    $p = Join-Path $src "DSperate\$f"; if (-not (Test-Path $p)) { $p = Join-Path $src $f }
    Copy-Item $p $Dest -Force
}
New-Item -ItemType Directory 'C:\Games\DS' -Force | Out-Null
$vbs = Join-Path $Dest 'DSperate-Launcher.vbs'
$lnk = Join-Path "$env:ProgramData\Microsoft\Windows\Start Menu\Programs" 'DSperate.lnk'
$s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
$s.TargetPath = "$env:SystemRoot\System32\wscript.exe"; $s.Arguments = "`"$vbs`""; $s.WorkingDirectory = $Dest
$s.IconLocation = (Join-Path $Dest 'DSperate.ico') + ',0'; $s.Description = 'DSperate (Nintendo DS emulator): games and settings'; $s.Save()
# .nds opens in DSperate through the launcher (no console window).
& reg.exe add 'HKLM\SOFTWARE\Classes\.nds' /ve /d 'DSperate.Rom' /f | Out-Null
& reg.exe add 'HKLM\SOFTWARE\Classes\DSperate.Rom' /ve /d 'Nintendo DS game' /f | Out-Null
& reg.exe add 'HKLM\SOFTWARE\Classes\DSperate.Rom\DefaultIcon' /ve /d "$(Join-Path $Dest 'DSperate.ico'),0" /f | Out-Null
& reg.exe add 'HKLM\SOFTWARE\Classes\DSperate.Rom\shell\open\command' /f | Out-Null
# Set through the registry provider: Windows PowerShell drops the inner quotes it passes to reg.exe.
Set-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Classes\DSperate.Rom\shell\open\command' -Name '(default)' -Value "`"$env:SystemRoot\System32\wscript.exe`" `"$vbs`" `"%1`""
"DSperate installed to $Dest ($([int]((Get-ChildItem $Dest -Recurse -File | Measure-Object Length -Sum).Sum/1MB)) MB); shortcut $lnk; .nds opens in it"
