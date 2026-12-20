# Installs Azahar (Nintendo 3DS emulator; our own Windows ARM64 build of 2127.1.1 for the Vita's ARMv8.0 cores)
# for all users. Settings, saves and games' data go to the user's
# %APPDATA%\Azahar. Azahar-defaults (Vulkan, async shaders on, Accurate multiplication off, VSync off, audio
# stretching on, the Vita pad mapped in Xbox mode) is kept
# in <Dest>\VitaDefaults; Set-VitaDefaults.ps1 -UserDefaults copies it for a user who has no settings yet.
# The Mali drivers set Azahar's own driver defaults themselves (no geometry shaders, CPU descriptor copies).
param([Parameter(Mandatory)][string]$Zip, [string]$Dest = "$env:ProgramFiles\Azahar")
$ErrorActionPreference = 'Stop'
if (Get-Process azahar -ErrorAction SilentlyContinue) { throw 'Azahar is running; close it first.' }
$tmp = Join-Path $env:TEMP ("azahar-" + [guid]::NewGuid().ToString('N'))
Expand-Archive -Path $Zip -DestinationPath $tmp
$exe = Get-ChildItem $tmp -Recurse -Filter 'azahar.exe' | Select-Object -First 1
if (-not $exe) { Remove-Item $tmp -Recurse -Force; throw 'azahar.exe is not in the archive.' }
New-Item -ItemType Directory $Dest -Force | Out-Null
Copy-Item (Join-Path $exe.DirectoryName '*') $Dest -Recurse -Force
Remove-Item $tmp -Recurse -Force
# A user folder next to azahar.exe would make it portable (settings in Program Files): never ship one.
if (Test-Path (Join-Path $Dest 'user')) { Remove-Item (Join-Path $Dest 'user') -Recurse -Force }
$defaults = Join-Path $PSScriptRoot 'Azahar-defaults'
if (Test-Path $defaults) { Copy-Item $defaults (Join-Path $Dest 'VitaDefaults') -Recurse -Force }
$lnk = Join-Path "$env:ProgramData\Microsoft\Windows\Start Menu\Programs" 'Azahar.lnk'
$s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
$s.TargetPath = Join-Path $Dest 'azahar.exe'; $s.WorkingDirectory = $Dest; $s.Description = 'Azahar (Nintendo 3DS emulator)'; $s.Save()
"Azahar installed to $Dest ($([int]((Get-ChildItem $Dest -Recurse -File | Measure-Object Length -Sum).Sum/1MB)) MB); shortcut $lnk"
