# Installs Moonlight (game streaming client; our Windows ARM64 build of moonlight-stream/moonlight-qt,
# built with vita/build.sh of notime2d8/moonlight-qt rg-vita-pro) to Program Files\Moonlight Game Streaming, with a Start menu
# entry and the same firewall exception upstream's installer adds. Settings go to the user's registry
# (HKCU\Software\Moonlight Game Streaming Project): the zip has no portable.dat.
param([Parameter(Mandatory)][string]$Zip, [string]$Dest = "$env:ProgramFiles\Moonlight Game Streaming")
$ErrorActionPreference = 'Stop'
if (Get-Process Moonlight -ErrorAction SilentlyContinue) { throw 'Moonlight is running; close it first.' }
$tmp = Join-Path $env:TEMP ("moonlight-" + [guid]::NewGuid().ToString('N'))
Expand-Archive -Path $Zip -DestinationPath $tmp
$exe = Get-ChildItem $tmp -Recurse -Filter 'Moonlight.exe' | Select-Object -First 1
if (-not $exe) { Remove-Item $tmp -Recurse -Force; throw 'Moonlight.exe is not in the archive.' }
if (Test-Path $Dest) { Remove-Item $Dest -Recurse -Force }
New-Item -ItemType Directory $Dest -Force | Out-Null
Copy-Item (Join-Path $exe.DirectoryName '*') $Dest -Recurse -Force
Remove-Item $tmp -Recurse -Force
$target = Join-Path $Dest 'Moonlight.exe'
$lnk = Join-Path "$env:ProgramData\Microsoft\Windows\Start Menu\Programs" 'Moonlight.lnk'
$s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
$s.TargetPath = $target; $s.WorkingDirectory = $Dest; $s.Description = 'Moonlight (stream games from a PC)'; $s.Save()
# Inbound exception for the program (any profile), as the upstream installer's FirewallException.
& netsh.exe advfirewall firewall delete rule name='Moonlight Game Streaming Client' program="$target" | Out-Null
& netsh.exe advfirewall firewall add rule name='Moonlight Game Streaming Client' dir=in action=allow program="$target" enable=yes profile=any | Out-Null
"Moonlight installed to $Dest ($([int]((Get-ChildItem $Dest -Recurse -File | Measure-Object Length -Sum).Sum/1MB)) MB); shortcut $lnk"
