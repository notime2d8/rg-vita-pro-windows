# Vita-FirstSetup.ps1 - RG Vita Pro first-start setup (deployment image r7).
#
# Runs once as SYSTEM from C:\Windows\Setup\Scripts\SetupComplete.cmd, at the
# end of Windows setup and before the first sign-in screen. It can also be run
# again by hand from an administrator prompt (Run-FirstSetup.cmd); every step
# checks what is already there.
#
# Steps (each one is logged; a failed step does not stop the others):
#   1. Grow C: to the whole card (the image is made for a 32 GB card).
#      Then take the drive letter off the WINPE partition (the deployment
#      volume, otherwise D: in Explorer); the partition itself is unchanged.
#   2. Delete C:\install.wim (6.6 GB; only the deployment needed it).
#   3. Microsoft Visual C++ runtimes (ARM64, x64, x86).
#   4. Vulkan loader (vulkan-1.dll) for ARM64, x64 and x86 programs.
#   5. Graphics settings store: the Vulkan driver's opt-in switch for all programs.
#   6. Emulators: PPSSPP, Dolphin, DuckStation, ARMSX2, DSperate, Azahar; Moonlight
#      (game streaming); VLC.
#   7. OpenSSH Server: installed, but turned off (service disabled, no keys,
#      no firewall opening). See C:\VitaTools\RemoteAccess\README-SSH.txt.
#   8. Vita defaults: power button, display timeout, touch keyboard, panel,
#      OneDrive off (not uninstalled), and the VitaControl panel with its
#      sign-in task.
#   9. A one-time sign-in task that installs the Mali graphics driver and
#      restarts Windows once (Mali stays out of Windows setup itself).
#
# Log: C:\VitaTools\Setup\FirstSetup.log
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$log = Join-Path $root 'FirstSetup.log'

function Say([string]$text) {
    $line = '[{0}] {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $text
    Add-Content -Path $log -Value $line -Encoding ASCII
    Write-Host $line
}
$failed = New-Object System.Collections.Generic.List[string]
function Step([string]$name, [scriptblock]$body) {
    Say "== $name"
    try {
        & $body 2>&1 | ForEach-Object { if ("$_".Trim()) { Say "   $_" } }
        Say '   done'
    } catch {
        Say "   FAILED: $($_.Exception.Message)"
        $failed.Add($name)
    }
}
function Run-Exe([string]$file, [string]$arguments, [int[]]$ok = @(0)) {
    $p = Start-Process -FilePath $file -ArgumentList $arguments -Wait -PassThru -WindowStyle Hidden
    if ($ok -notcontains $p.ExitCode) { throw "$file $arguments returned $($p.ExitCode)" }
    "$(Split-Path $file -Leaf) returned $($p.ExitCode)"
}

Say "First-start setup, image r7, running as $([Security.Principal.WindowsIdentity]::GetCurrent().Name)."

Step 'Grow C: to the whole card' {
    $part = Get-Partition -DriveLetter C
    $max = (Get-PartitionSupportedSize -DriveLetter C).SizeMax
    if ($max -gt $part.Size + 512MB) {
        Resize-Partition -DriveLetter C -Size $max
        "C: grown from {0:n1} GB to {1:n1} GB" -f ($part.Size / 1GB), ($max / 1GB)
    } else {
        "C: already fills the card ({0:n1} GB)" -f ($part.Size / 1GB)
    }
}

Step 'Hide the WINPE partition (no drive letter)' {
    # Only the drive letter in this Windows goes; Windows' mount manager
    # remembers the volume without one, so it stays hidden after restarts.
    # Not by GPT attributes: WinPE's startnet.cmd finds the deployment by
    # drive letter (VITAPE.TAG + deploy-vita-sd.cmd), so a "no drive letter"
    # or "hidden" attribute would also stop the setup repair, and a PC would
    # no longer show WINPE for deploy.log or VitaResetSetup.tag. The firmware
    # and WinPE never read this Windows' drive letters.
    $disk = (Get-Partition -DriveLetter $env:SystemDrive.TrimEnd(':')).DiskNumber
    $found = $false
    foreach ($part in @(Get-Partition -DiskNumber $disk | Where-Object { $_.GptType -eq '{ebd0a0a2-b9e5-4433-87c0-68b6b72699c7}' })) {
        $vol = $part | Get-Volume -ErrorAction SilentlyContinue
        if (-not $vol -or "$($vol.FileSystemLabel)".Trim() -ne 'WINPE') { continue }
        $found = $true
        if (-not $part.DriveLetter -or $part.DriveLetter -eq [char]0) { "WINPE (partition $($part.PartitionNumber)) has no drive letter"; continue }
        $path = '{0}:\' -f $part.DriveLetter
        if (-not (Test-Path -LiteralPath (Join-Path $path 'VITAPE.TAG'))) { "$path is labelled WINPE but has no VITAPE.TAG; left alone"; continue }
        Remove-PartitionAccessPath -DiskNumber $disk -PartitionNumber $part.PartitionNumber -AccessPath $path
        "WINPE drive letter $path removed (partition $($part.PartitionNumber))"
    }
    if (-not $found) { 'no WINPE partition on the Windows card' }
}

Step 'Second card on D:' {
    # At the first start WINPE still held D:, so a second microSD card that
    # was already in its slot became E: and Windows remembers that. Games and
    # emulator paths (D:\Roms) expect D:. A card put in later gets D: by itself.
    $disk = (Get-Partition -DriveLetter $env:SystemDrive.TrimEnd(':')).DiskNumber
    $parts = @(Get-Disk | Where-Object { $_.Number -ne $disk -and $_.BusType -eq 'SD' } |
        ForEach-Object { Get-Partition -DiskNumber $_.Number -ErrorAction SilentlyContinue } |
        Where-Object { $_.DriveLetter -and $_.DriveLetter -ne [char]0 })
    if ($parts.Count -eq 0) { 'no second card with a drive letter' }
    elseif ($parts.Count -gt 1) { "the second card has $($parts.Count) lettered partitions; left alone" }
    elseif ($parts[0].DriveLetter -eq 'D') { 'the second card is D: already' }
    elseif (Test-Path -LiteralPath 'D:\') { "D: is in use; the second card stays $($parts[0].DriveLetter):" }
    else {
        # A letter Windows kept for something that is gone would refuse the move.
        Remove-ItemProperty -Path 'HKLM:\SYSTEM\MountedDevices' -Name '\DosDevices\D:' -ErrorAction SilentlyContinue
        Set-Partition -DiskNumber $parts[0].DiskNumber -PartitionNumber $parts[0].PartitionNumber -NewDriveLetter D
        "second card moved from $($parts[0].DriveLetter): to D:"
    }
}

Step 'Delete C:\install.wim' {
    $wim = Join-Path $env:SystemDrive 'install.wim'
    if (Test-Path -LiteralPath $wim) { Remove-Item -LiteralPath $wim -Force; 'deleted' } else { 'not present' }
}

Step 'Visual C++ runtimes' {
    & (Join-Path $root 'Runtime\Install-VCRedist.ps1') -Dir (Join-Path $root 'Runtime')
}

Step 'Vulkan loader' {
    # System32 gets the ARM64X build: ARM64 and x64 (emulated) programs both
    # load it. A plain ARM64 loader fails to load in x64 programs (error 193),
    # which then find no Vulkan device (FurMark 2, December 9). ARM64X and
    # ARM64 builds of one loader share its version, so a different file of
    # the same version is replaced too.
    foreach ($pair in @(@('arm64x', "$env:SystemRoot\System32"), @('x86', "$env:SystemRoot\SysWOW64"))) {
        $src = Join-Path $root "Runtime\Vulkan\$($pair[0])\vulkan-1.dll"
        $dst = Join-Path $pair[1] 'vulkan-1.dll'
        $have = if (Test-Path -LiteralPath $dst) { [version](Get-Item -LiteralPath $dst).VersionInfo.FileVersion } else { $null }
        $new = [version](Get-Item -LiteralPath $src).VersionInfo.FileVersion
        $same = $have -and $have -eq $new -and (Get-FileHash -LiteralPath $dst).Hash -eq (Get-FileHash -LiteralPath $src).Hash
        if ($have -and ($have -gt $new -or $same)) { "$dst is already $have" } else { Copy-Item -LiteralPath $src -Destination $dst -Force; "$dst $new ($($pair[0]))" }
    }
}

Step 'Graphics settings store' {
    # The Vulkan driver refuses this GPU unless PAN_I_WANT_A_BROKEN_VULKAN_DRIVER
    # is set; the drivers read it from here for every program.
    # Every Direct3D device reserves its whole tiler heap (32 MB) up front,
    # and these desktop programs only draw flat panels: 8 MB each saves about
    # 170 MB of RAM (December 16, 2026). dwm keeps 32: at 8 it saved almost
    # nothing and its memory is mostly screen-sized surfaces.
    $small = 'explorer.exe', 'startmenuexperiencehost.exe', 'searchhost.exe',
             'textinputhost.exe', 'shellexperiencehost.exe', 'tabtip.exe'
    $lm = [Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine', 'Registry64')
    try {
        $k = $lm.CreateSubKey('SOFTWARE\VitaMali\Graphics\Global')
        try { $k.SetValue('PAN_I_WANT_A_BROKEN_VULKAN_DRIVER', '1', 'String') } finally { $k.Dispose() }
        foreach ($exe in $small) {
            $k = $lm.CreateSubKey("SOFTWARE\VitaMali\Graphics\Apps\$exe")
            try { $k.SetValue('MALIKM_TILER_HEAP_MB', '8', 'String') } finally { $k.Dispose() }
        }
    } finally { $lm.Dispose() }
    'Global PAN_I_WANT_A_BROKEN_VULKAN_DRIVER = 1'
    "MALIKM_TILER_HEAP_MB = 8 for $($small -join ', ')"
}

Step 'PPSSPP' {
    $zip = Get-ChildItem (Join-Path $root 'Apps') -Filter 'PPSSPP*.zip' | Select-Object -First 1
    & (Join-Path $root 'Apps\Install-PPSSPP.ps1') -Zip $zip.FullName
}
Step 'Dolphin' {
    $arc = Get-ChildItem (Join-Path $root 'Apps') -Filter 'dolphin*.7z' | Select-Object -First 1
    & (Join-Path $root 'Apps\Install-Dolphin.ps1') -Archive $arc.FullName
}
Step 'DuckStation' {
    $zip = Get-ChildItem (Join-Path $root 'Apps') -Filter 'duckstation*.zip' | Select-Object -First 1
    & (Join-Path $root 'Apps\Install-DuckStation.ps1') -Zip $zip.FullName
}
Step 'ARMSX2' {
    $zip = Get-ChildItem (Join-Path $root 'Apps') -Filter 'ARMSX2*.zip' | Select-Object -First 1
    & (Join-Path $root 'Apps\Install-ARMSX2.ps1') -Zip $zip.FullName
}
Step 'DSperate' {
    $zip = Get-ChildItem (Join-Path $root 'Apps') -Filter 'dsperate*.zip' | Select-Object -First 1
    & (Join-Path $root 'Apps\Install-DSperate.ps1') -Zip $zip.FullName
}
Step 'Azahar' {
    $zip = Get-ChildItem (Join-Path $root 'Apps') -Filter 'azahar*.zip' | Select-Object -First 1
    & (Join-Path $root 'Apps\Install-Azahar.ps1') -Zip $zip.FullName
}
Step 'Moonlight' {
    $zip = Get-ChildItem (Join-Path $root 'Apps') -Filter 'Moonlight*.zip' | Select-Object -First 1
    & (Join-Path $root 'Apps\Install-Moonlight.ps1') -Zip $zip.FullName
}
Step 'VLC media player' {
    # VideoLAN's own ARM64 installer (3.0.24, supplied by the user), silent, English.
    $exe = Get-ChildItem (Join-Path $root 'Apps') -Filter 'vlc-*-winarm64.exe' | Select-Object -First 1
    if (-not $exe) { throw 'the VLC installer is not in Apps' }
    Run-Exe $exe.FullName '/L=1033 /S'
    "VLC: $(Test-Path (Join-Path $env:ProgramFiles 'VideoLAN\VLC\vlc.exe'))"
}

Step 'Trust the CPU idle timer HAL extension (for setup CPU Idle States = Core power-down)' {
    $cer = 'C:\VitaTools\Drivers\HalExtRk3576Timer\RGVitaProHalExtTest.cer'
    & certutil.exe -addstore Root $cer | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "certutil failed ($LASTEXITCODE)" }
}

Step 'OpenSSH Server (installed, turned off)' {
    $ssh = Join-Path $env:SystemDrive 'VitaTools\RemoteAccess'
    if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) {
        $msi = Get-ChildItem $ssh -Filter 'OpenSSH-ARM64*.msi' -ErrorAction SilentlyContinue | Select-Object -First 1
        # build.sh adds the installer only with --ssh-key: without it there is
        # no SSH server at all, which is not an error.
        if (-not $msi) { 'not in this image (built without --ssh-key); no SSH server'; return }
        Run-Exe 'msiexec.exe' ('/i "{0}" /qn /norestart /l*v "{1}"' -f $msi.FullName, (Join-Path $root 'OpenSSH-msi.log')) @(0, 3010)
    } else { 'already installed' }
    Stop-Service sshd -Force -ErrorAction SilentlyContinue
    Set-Service sshd -StartupType Disabled
    Get-NetFirewallRule -ErrorAction SilentlyContinue | Where-Object {
        $_.DisplayName -match 'ssh' -or $_.Name -match 'ssh'
    } | ForEach-Object { Disable-NetFirewallRule -Name $_.Name; "firewall rule off: $($_.DisplayName)" }
    "sshd: $((Get-Service sshd).Status), start type $((Get-Service sshd).StartType)"
}

Step 'Vita defaults and VitaControl' {
    & (Join-Path $root 'Set-VitaDefaults.ps1') -VitaControlSource (Join-Path $root 'VitaControl\VitaControl.exe')
}

Step 'Remove preinstalled ads and trials' {
    # The user's pick (2026-12-04): ads and trials go; Store, Edge, Terminal, Notepad, Paint, Photos,
    # Calculator, Snipping Tool, Windows Security, media and Xbox apps stay. Removed before the first
    # sign-in, so the new account never gets them.
    $gone = 'Clipchamp.Clipchamp', 'Microsoft.549981C3F5F10', 'Microsoft.BingNews', 'Microsoft.BingWeather',
        'Microsoft.GetHelp', 'Microsoft.Getstarted', 'Microsoft.MicrosoftOfficeHub', 'Microsoft.MicrosoftSolitaireCollection',
        'Microsoft.OutlookForWindows', 'microsoft.windowscommunicationsapps', 'Microsoft.People', 'Microsoft.Todos',
        'MicrosoftTeams', 'MicrosoftCorporationII.MicrosoftFamily', 'Microsoft.WindowsFeedbackHub', 'Microsoft.WindowsMaps',
        'Microsoft.Windows.DevHome', 'MicrosoftCorporationII.QuickAssist'
    # Since r13 WinPE no longer removes VitaHardware\RemoveApps.txt's list from the offline image (one slow
    # DISM call per app); deploy-vita-sd.cmd copies the list here and it is removed with the apps above.
    $list = Join-Path $root 'RemoveApps.txt'
    if (Test-Path $list) {
        $gone += Get-Content $list | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') }
        $gone = $gone | Sort-Object -Unique
    }
    $n = 0
    foreach ($p in Get-AppxProvisionedPackage -Online | Where-Object { $gone -contains $_.DisplayName }) {
        try { Remove-AppxProvisionedPackage -Online -PackageName $p.PackageName -ErrorAction Stop | Out-Null; $n++ }
        catch { "could not remove $($p.DisplayName): $($_.Exception.Message)" }
    }
    "removed $n provisioned apps"
    # Copilot is not a provisioned app: Windows keeps it in Windows\InboxApps
    # and installs it for each new account at its first sign-in (December 11,
    # 2026). The Deprovisioned key is what Remove-AppxProvisionedPackage leaves
    # for the apps above; it keeps Windows from installing Copilot for new
    # accounts and after updates. Vita-FirstLogon.ps1 removes any copy that
    # still arrives.
    foreach ($family in 'Microsoft.Copilot_8wekyb3d8bbwe') {
        New-Item -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Appx\AppxAllUserStore\Deprovisioned\$family" -Force | Out-Null
        "deprovisioned $family"
    }
}

Step 'Start menu: VitaControl shortcut and pins' {
    $programs = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs'
    $vc = Join-Path $env:ProgramFiles 'VitaControl\VitaControl.exe'
    if (Test-Path $vc) {
        $s = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $programs 'VitaControl.lnk'))
        $s.TargetPath = $vc; $s.WorkingDirectory = Split-Path $vc; $s.Description = 'RG Vita Pro control panel'; $s.Save()
    }
    # Our apps first, then a few of Windows'. Windows 11 Home ignored LayoutModification.json on r7e
    # (2026-12-07): Start used a pin list it downloads at the first sign-in, with install-on-tap tiles for
    # Outlook, Solitaire, WhatsApp, Adobe Express and LinkedIn. The Start pins policy value below is what
    # Start did read on that card, and DisableCloudOptimizedContent keeps the downloaded list away.
    $pins = @()
    foreach ($l in 'PPSSPP', 'Dolphin', 'DuckStation', 'ARMSX2', 'DSperate', 'Azahar', 'Moonlight', 'VitaControl', 'VideoLAN\VLC media player') {
        if (Test-Path (Join-Path $programs "$l.lnk")) { $pins += @{ desktopAppLink = "%ALLUSERSPROFILE%\Microsoft\Windows\Start Menu\Programs\$l.lnk" } }
    }
    $pins += @{ desktopAppLink = '%ALLUSERSPROFILE%\Microsoft\Windows\Start Menu\Programs\Microsoft Edge.lnk' }
    $pins += @{ desktopAppId = 'Microsoft.Windows.Explorer' }
    $pins += @{ packagedAppId = 'windows.immersivecontrolpanel_cw5n1h2txyewy!microsoft.windows.immersivecontrolpanel' }
    $pins += @{ packagedAppId = 'Microsoft.WindowsStore_8wekyb3d8bbwe!App' }
    $pins += @{ packagedAppId = 'Microsoft.WindowsNotepad_8wekyb3d8bbwe!App' }
    $pins += @{ packagedAppId = 'Microsoft.WindowsTerminal_8wekyb3d8bbwe!App' }
    $shell = 'C:\Users\Default\AppData\Local\Microsoft\Windows\Shell'
    New-Item -ItemType Directory $shell -Force | Out-Null
    $json = @{ pinnedList = $pins } | ConvertTo-Json -Depth 4
    [IO.File]::WriteAllText((Join-Path $shell 'LayoutModification.json'), $json, (New-Object Text.UTF8Encoding($false)))
    # Registry.SetValue, not New-Item -Force: that empties a key that is already there.
    $policy = 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\PolicyManager\current\device\Start'
    [Microsoft.Win32.Registry]::SetValue($policy, 'ConfigureStartPins', (@{ pinnedList = $pins } | ConvertTo-Json -Depth 4 -Compress), 'String')
    [Microsoft.Win32.Registry]::SetValue($policy, 'ConfigureStartPins_ProviderSet', 1, 'DWord')
    [Microsoft.Win32.Registry]::SetValue('HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\CloudContent', 'DisableCloudOptimizedContent', 1, 'DWord')
    "$($pins.Count) pins"
}

Step 'Mali graphics driver at first sign-in' {
    $name = 'VitaFirstLogon'
    $ps = Join-Path $PSHOME 'powershell.exe'
    $arg = '-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}"' -f (Join-Path $root 'Vita-FirstLogon.ps1')
    $action = New-ScheduledTaskAction -Execute $ps -Argument $arg
    $trigger = New-ScheduledTaskTrigger -AtLogOn
    $principal = New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 30)
    Register-ScheduledTask -TaskName $name -TaskPath '\' -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Description 'RG Vita Pro: installs the Mali graphics driver once at the first sign-in, then removes itself.' -Force | Out-Null
    "task $name registered"
}

if ($failed.Count) {
    Say "First-start setup finished with failed steps: $($failed -join '; '). Run C:\VitaTools\Setup\Run-FirstSetup.cmd as administrator to try them again."
} else {
    Say 'First-start setup finished; every step done.'
    Set-Content -Path (Join-Path $root 'FirstSetup.done') -Value (Get-Date -Format s) -Encoding ASCII
}
exit 0
