# Installs DuckStation (Windows ARM64, stable release zip from github.com/stenzek/duckstation) for all users.
# Settings, memory cards and BIOS go to the user's %LOCALAPPDATA%\DuckStation (no portable.txt is created).
# DuckStation-defaults (Vulkan, the Vita's pad in Xbox mode with rumble, the Vita Pro input profile) is kept in
# <Dest>\VitaDefaults; Set-VitaDefaults.ps1 -UserDefaults copies it for a user who has no settings yet.
param([Parameter(Mandatory)][string]$Zip, [string]$Dest = "$env:ProgramFiles\DuckStation")
$ErrorActionPreference = 'Stop'
if (Get-Process duckstation* -ErrorAction SilentlyContinue) { throw 'DuckStation is running; close it first.' }
$tmp = Join-Path $env:TEMP ("duckstation-" + [guid]::NewGuid().ToString('N'))
Expand-Archive -Path $Zip -DestinationPath $tmp
$exe = Get-ChildItem $tmp -Recurse -Filter 'duckstation-qt-*.exe' | Select-Object -First 1
if (-not $exe) { Remove-Item $tmp -Recurse -Force; throw 'duckstation-qt exe is not in the archive.' }
New-Item -ItemType Directory $Dest -Force | Out-Null
Copy-Item (Join-Path $exe.DirectoryName '*') $Dest -Recurse -Force
Remove-Item $tmp -Recurse -Force
$defaults = Join-Path $PSScriptRoot 'DuckStation-defaults'
if (Test-Path $defaults) { Copy-Item $defaults (Join-Path $Dest 'VitaDefaults') -Recurse -Force }
$lnk = Join-Path "$env:ProgramData\Microsoft\Windows\Start Menu\Programs" 'DuckStation.lnk'
$s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
$s.TargetPath = Join-Path $Dest $exe.Name; $s.WorkingDirectory = $Dest; $s.Description = 'DuckStation (PlayStation emulator)'; $s.Save()
"DuckStation installed to $Dest ($([int]((Get-ChildItem $Dest -Recurse -File | Measure-Object Length -Sum).Sum/1MB)) MB, $($exe.Name)); shortcut $lnk"
