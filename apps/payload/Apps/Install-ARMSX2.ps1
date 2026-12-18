# Installs ARMSX2 (PS2 emulator; upstream 3.0.4 + our Windows on ARM cache flush, build 11e9e4e) with the Vita kit:
# portable mode, per-game GPU fixes, Vulkan renderer seed, "RG Vita" controls) to C:\Games\ARMSX2.
# Portable: settings, memory cards, saves and the BIOS stay in that folder, so users get Modify on it.
# The BIOS is not included: put the one from your own PS2 in C:\Games\ARMSX2\bios.
param([Parameter(Mandatory)][string]$Zip, [string]$Dest = 'C:\Games\ARMSX2')
$ErrorActionPreference = 'Stop'
if (Get-Process ARMSX2 -ErrorAction SilentlyContinue) { throw 'ARMSX2 is running; close it first.' }
$tmp = Join-Path $env:TEMP ("armsx2-" + [guid]::NewGuid().ToString('N'))
Expand-Archive -Path $Zip -DestinationPath $tmp
$exe = Get-ChildItem $tmp -Recurse -Filter 'ARMSX2.exe' | Select-Object -First 1
if (-not $exe) { Remove-Item $tmp -Recurse -Force; throw 'ARMSX2.exe is not in the archive.' }
New-Item -ItemType Directory $Dest -Force | Out-Null
Copy-Item (Join-Path $exe.DirectoryName '*') $Dest -Recurse -Force
Remove-Item $tmp -Recurse -Force
& icacls.exe $Dest /grant '*S-1-5-32-545:(OI)(CI)M' /T /Q | Out-Null
$lnk = Join-Path "$env:ProgramData\Microsoft\Windows\Start Menu\Programs" 'ARMSX2.lnk'
$s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
$s.TargetPath = Join-Path $Dest 'ARMSX2.exe'; $s.WorkingDirectory = $Dest; $s.Description = 'ARMSX2 (PS2 emulator)'; $s.Save()
"ARMSX2 installed to $Dest ($([int]((Get-ChildItem $Dest -Recurse -File | Measure-Object Length -Sum).Sum/1MB)) MB); shortcut $lnk"
