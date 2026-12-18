# Installs Dolphin (Windows ARM64) for all users from its .7z: program files, Start menu shortcut.
# Windows' own tar.exe (libarchive) reads .7z. Settings and saves stay in the user's %APPDATA%\Dolphin Emulator;
# Dolphin-defaults (Vulkan, the Vita's GameCube pad and Wii remote mapping) go to VitaDefaults for Set-VitaDefaults.
param([Parameter(Mandatory)][string]$Archive, [string]$Dest = "$env:ProgramFiles\Dolphin")
$ErrorActionPreference = 'Stop'
if (Get-Process Dolphin -ErrorAction SilentlyContinue) { throw 'Dolphin is running; close it first.' }
$tmp = Join-Path $env:TEMP ("dolphin-" + [guid]::NewGuid().ToString('N')); New-Item -ItemType Directory $tmp | Out-Null
& "$env:SystemRoot\System32\tar.exe" -xf $Archive -C $tmp
if ($LASTEXITCODE -ne 0) { Remove-Item $tmp -Recurse -Force; throw "tar failed ($LASTEXITCODE)" }
$exe = Get-ChildItem $tmp -Recurse -Filter 'Dolphin.exe' | Select-Object -First 1
if (-not $exe) { Remove-Item $tmp -Recurse -Force; throw 'Dolphin.exe is not in the archive.' }
New-Item -ItemType Directory $Dest -Force | Out-Null
Copy-Item (Join-Path $exe.DirectoryName '*') $Dest -Recurse -Force
Remove-Item $tmp -Recurse -Force
$defaults = Join-Path $PSScriptRoot 'Dolphin-defaults'
if (Test-Path $defaults) { Copy-Item $defaults (Join-Path $Dest 'VitaDefaults') -Recurse -Force }
$lnk = Join-Path "$env:ProgramData\Microsoft\Windows\Start Menu\Programs" 'Dolphin.lnk'
$s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
$s.TargetPath = Join-Path $Dest 'Dolphin.exe'; $s.WorkingDirectory = $Dest; $s.Description = 'Dolphin (GameCube and Wii emulator)'; $s.Save()
"Dolphin installed to $Dest ($((Get-ChildItem $Dest -Recurse -File | Measure-Object).Count) files, $([int]((Get-ChildItem $Dest -Recurse -File | Measure-Object Length -Sum).Sum/1MB)) MB); shortcut $lnk"
