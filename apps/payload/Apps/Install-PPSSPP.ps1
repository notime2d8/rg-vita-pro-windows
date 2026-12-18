# Installs PPSSPP (Windows ARM64) for all users: program files, Start menu shortcut.
# Usage: powershell -ExecutionPolicy Bypass -File Install-PPSSPP.ps1 -Zip <path to the zip>
param([Parameter(Mandatory)][string]$Zip, [string]$Dest = "$env:ProgramFiles\PPSSPP")
$ErrorActionPreference = 'Stop'
if (Get-Process PPSSPPWindowsARM64 -ErrorAction SilentlyContinue) { throw 'PPSSPP is running; close it first.' }
$tmp = Join-Path $env:TEMP ("ppsspp-" + [guid]::NewGuid().ToString('N'))
Expand-Archive -Path $Zip -DestinationPath $tmp
$exe = Get-ChildItem $tmp -Recurse -Filter 'PPSSPPWindowsARM64.exe' | Select-Object -First 1
if (-not $exe) { Remove-Item $tmp -Recurse -Force; throw 'PPSSPPWindowsARM64.exe is not in the archive.' }
New-Item -ItemType Directory $Dest -Force | Out-Null
Copy-Item (Join-Path $exe.DirectoryName '*') $Dest -Recurse -Force
Remove-Item $tmp -Recurse -Force
# installed.txt: PPSSPP keeps saves and settings in the user's Documents\PPSSPP instead of the program folder.
Set-Content (Join-Path $Dest 'installed.txt') '' -Encoding ASCII
$defaults = Join-Path $PSScriptRoot 'PPSSPP-defaults'
if (Test-Path $defaults) { Copy-Item $defaults (Join-Path $Dest 'VitaDefaults') -Recurse -Force }
$lnk = Join-Path "$env:ProgramData\Microsoft\Windows\Start Menu\Programs" 'PPSSPP.lnk'
$s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
$s.TargetPath = Join-Path $Dest 'PPSSPPWindowsARM64.exe'; $s.WorkingDirectory = $Dest; $s.Description = 'PPSSPP (PSP emulator)'; $s.Save()
"PPSSPP installed to $Dest ($((Get-ChildItem $Dest -Recurse -File | Measure-Object).Count) files); shortcut $lnk"
