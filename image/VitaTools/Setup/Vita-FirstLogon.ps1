# Vita-FirstLogon.ps1 - runs as SYSTEM from the one-time task VitaFirstLogon
# at the first sign-in. Installs the Mali graphics driver from C:\VitaTools\Mali
# and restarts Windows once, after a one-minute notice. Mali is kept out of
# Windows setup itself: with Mali running, every first-run setup page timed out
# (November 29, 2026).
#
# Log: C:\VitaTools\Setup\FirstLogon.log. If the graphics driver never comes on,
# C:\VitaTools\Enable-VitaMali.cmd (Run as administrator) does the same by hand.
#
# First-run display hold (December 8, 2026: the panel timed out during setup and
# the Vita looked dead). The deployment (deploy-vita-sd.cmd step 5) turns the
# display and sleep timeouts off as power policy values, before Windows first
# starts, and sets DisplayHold = 1 under HKLM\SOFTWARE\VitaMali\FirstLogon.
# The plans' own daily values (Set-VitaDefaults.ps1) stay as they are under the
# policy. This script deletes the policy values when its work is done. As a
# backstop, -DisplayHold Register (unattend.xml specialize) adds the task
# VitaDisplayHold, which runs this script with -DisplayHold Check at each
# sign-in: it ends the hold when VitaFirstLogon is gone, or at the second real
# sign-in if VitaFirstLogon has not finished by then.
param([ValidateSet('Register', 'Check')][string]$DisplayHold)
$ErrorActionPreference = 'Stop'
$log = Join-Path $PSScriptRoot 'FirstLogon.log'
$task = 'VitaFirstLogon'
$holdTask = 'VitaDisplayHold'
$state = 'HKLM:\SOFTWARE\VitaMali\FirstLogon'
# Display off (VIDEOIDLE) and sleep after (STANDBYIDLE); deploy-vita-sd.cmd holds the same two.
$holdSettings = '3c0bc021-c8a8-4e07-a973-6b14cbcb2b7e', '29f6c1db-86da-48c5-9fdb-f2b67b1f44da'
function Say([string]$text) {
    Add-Content -Path $log -Value ('[{0}] {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $text) -Encoding ASCII
}
function Test-Hold { (Get-ItemProperty -Path $state -Name DisplayHold -ErrorAction SilentlyContinue).DisplayHold -eq 1 }
function Restore-DisplayTimeouts([string]$why) {
    if (-not (Test-Hold)) { return }
    foreach ($setting in $holdSettings) {
        $key = "HKLM:\SOFTWARE\Policies\Microsoft\Power\PowerSettings\$setting"
        if (-not (Test-Path -LiteralPath $key)) { continue }
        foreach ($name in 'ACSettingIndex', 'DCSettingIndex') {
            Remove-ItemProperty -LiteralPath $key -Name $name -ErrorAction SilentlyContinue
        }
        $left = Get-Item -LiteralPath $key
        if (-not $left.Property -and -not $left.SubKeyCount) { Remove-Item -LiteralPath $key }
    }
    Set-ItemProperty -Path $state -Name DisplayHold -Value 0 -Type DWord
    Unregister-ScheduledTask -TaskName $holdTask -TaskPath '\' -Confirm:$false -ErrorAction SilentlyContinue
    Say "Display hold ended ($why): display and sleep timeouts back to the power plan's own values."
    # The power service reads policy values again on a policy refresh; the next restart does it in any case.
    try {
        Add-Type -Namespace Vita -Name Gp -MemberDefinition @'
[DllImport("userenv.dll", SetLastError = true)]
public static extern bool RefreshPolicyEx(bool machine, uint options);
'@ -ErrorAction Stop
        if (-not [Vita.Gp]::RefreshPolicyEx($true, 1)) { Say 'Display hold: policy refresh refused; the values go at the next restart.' }
    } catch { Say "Display hold: policy refresh: $($_.Exception.Message); the values go at the next restart." }
}
function Done([string]$why) {
    Say $why
    try { Restore-DisplayTimeouts 'first sign-in task finished' } catch { Say "Display hold: $($_.Exception.Message)" }
    Unregister-ScheduledTask -TaskName $task -TaskPath '\' -Confirm:$false -ErrorAction SilentlyContinue
    exit 0
}

# Windows setup signs in its own temporary account (defaultuser0) for the
# first-run pages, and that sign-in fires the sign-in tasks too. Returns $null
# once a real user's desktop is there, otherwise why not.
function Wait-Desktop {
    # The signed-in user's name can take a moment to appear, so check for up to
    # three minutes; setup's own account ends the wait at once.
    for ($i = 0; $i -lt 12; $i++) {
        $setup = Get-ItemProperty 'HKLM:\SYSTEM\Setup' -ErrorAction SilentlyContinue
        $user = (Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue).UserName
        $image = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Setup\State' -ErrorAction SilentlyContinue).ImageState
        $inSetup = ($setup.OOBEInProgress -eq 1) -or ($setup.SystemSetupInProgress -eq 1) -or
                   ($image -and $image -ne 'IMAGE_STATE_COMPLETE') -or (-not $user) -or ($user -like '*\defaultuser*')
        if (-not $inSetup -or $user -like '*\defaultuser*') { break }
        Start-Sleep -Seconds 15
    }
    if ($inSetup) { return "Sign-in during Windows setup (user '$user'); waiting for the first real sign-in." }
    # A local account made during setup (ms-cxh:localonly, r7b, December 4, 2026) is a real user while
    # setup still shows its privacy and other pages, and the flags above are already clear. Mali started
    # then stalled those pages again. So also wait for the desktop: Explorer running for a real user.
    # Up to 20 minutes; otherwise try again at the next sign-in.
    for ($i = 0; $i -lt 80; $i++) {
        $shell = Get-Process explorer -IncludeUserName -ErrorAction SilentlyContinue |
                 Where-Object { $_.UserName -and $_.UserName -notlike '*\defaultuser*' }
        if ($shell) { return $null }
        Start-Sleep -Seconds 15
    }
    return "No desktop yet (user '$user'); waiting for the next sign-in."
}

# -DisplayHold Register: from unattend.xml (specialize), before the setup pages.
# Task Scheduler COM, not the ScheduledTasks cmdlets (WMI) this early; allowed on battery.
function Register-DisplayHoldTask {
    if (-not (Test-Hold)) { Say 'Display hold: not set by the deployment; no VitaDisplayHold task.'; return }
    $svc = New-Object -ComObject Schedule.Service
    $svc.Connect()
    $def = $svc.NewTask(0)
    $def.RegistrationInfo.Description = 'RG Vita Pro: ends the first-run display hold if VitaFirstLogon did not, then removes itself.'
    $def.Principal.LogonType = 5            # service account (SYSTEM)
    $def.Principal.RunLevel = 1             # highest
    $def.Settings.DisallowStartIfOnBatteries = $false
    $def.Settings.StopIfGoingOnBatteries = $false
    $def.Settings.MultipleInstances = 2     # ignore new
    $def.Settings.ExecutionTimeLimit = 'PT1H'
    $null = $def.Triggers.Create(9)         # at sign-in, any user
    $action = $def.Actions.Create(0)
    $action.Path = Join-Path $PSHOME 'powershell.exe'
    $action.Arguments = '-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -DisplayHold Check' -f $PSCommandPath
    $null = $svc.GetFolder('\').RegisterTaskDefinition($holdTask, $def, 6, 'SYSTEM', $null, 5)
    Say "Display hold: display and sleep timeouts off for the first run; task $holdTask registered."
}

# -DisplayHold Check: the VitaDisplayHold task at each sign-in.
function Test-DisplayHold {
    if (-not (Test-Hold)) {
        Unregister-ScheduledTask -TaskName $holdTask -TaskPath '\' -Confirm:$false -ErrorAction SilentlyContinue
        return
    }
    if (Wait-Desktop) { return }   # setup's own sign-in, or no desktop: not counted
    $signIns = [int](Get-ItemProperty -Path $state -Name DisplayHoldSignIns -ErrorAction SilentlyContinue).DisplayHoldSignIns + 1
    Set-ItemProperty -Path $state -Name DisplayHoldSignIns -Value $signIns -Type DWord
    if (-not (Get-ScheduledTask -TaskName $task -TaskPath '\' -ErrorAction SilentlyContinue)) {
        Restore-DisplayTimeouts "sign-in $signIns, no $task task"
    } elseif ($signIns -ge 2) {
        Restore-DisplayTimeouts "sign-in $signIns and $task has not finished"
    } else {
        Say "Display hold: sign-in $signIns; $task ends the hold when it is done."
    }
}

if ($DisplayHold) {
    try {
        if ($DisplayHold -eq 'Register') { Register-DisplayHoldTask } else { Test-DisplayHold }
    } catch { Say "Display hold ($DisplayHold) FAILED: $($_.Exception.Message)" }
    exit 0
}

# SSH for the build PC. Images made for other people carry no key and SSH stays
# off. An image built with C:\VitaTools\RemoteAccess\vita_ed25519.pub turns it
# on here, once: key-only, local subnet only (Enable-VitaSsh.ps1).
function Enable-Ssh {
    $dir = Join-Path $env:SystemDrive 'VitaTools\RemoteAccess'
    if (-not (Test-Path -LiteralPath (Join-Path $dir 'vita_ed25519.pub'))) { return }
    $svc = Get-Service sshd -ErrorAction SilentlyContinue
    if ($svc -and $svc.Status -eq 'Running') { return }
    Say 'SSH: this image carries a key; turning the SSH server on.'
    $ErrorActionPreference = 'Continue'   # the script's own messages on the error stream must not stop it here
    $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir 'Enable-VitaSsh.ps1') 2>&1
    $out | ForEach-Object { Say "   $_" }
}

# build.sh --wifi-profile: a Wi-Fi profile for this card's owner. Added for every user,
# then deleted, since it holds the network's password in clear text.
function Add-WiFi {
    $dir = Join-Path $env:SystemDrive 'VitaTools\Setup\WiFi'
    if (-not (Test-Path -LiteralPath $dir)) { return }
    foreach ($x in @(Get-ChildItem -LiteralPath $dir -Filter '*.xml')) {
        $out = & netsh.exe wlan add profile filename="$($x.FullName)" user=all 2>&1
        if ($LASTEXITCODE -ne 0) { Say "Wi-Fi: not added yet ($out); next sign-in tries again."; return }
        Say 'Wi-Fi: network added.'
    }
    Remove-Item -LiteralPath $dir -Recurse -Force
}

# Lighter Windows (C:\VitaTools\Tune\VitaTune.ps1): background services, scheduled tasks and
# suggestions that cost the SD card, the RAM or the CPU are turned off, once. It runs here and
# not during Windows setup because its per-user values only reach a user who is signed in, and
# so that setup's own pages run on an unchanged Windows. Undo-VitaTune.cmd puts everything back;
# after that this does not run again (the Tune value below stays set).
# Copilot comes from Windows\InboxApps, not the provisioned apps, so Windows
# installs it at an account's first sign-in. Vita-FirstSetup.ps1 deprovisions it
# first; a copy that still arrived is removed here for every account.
function Remove-Copilot {
    $found = @(Get-AppxPackage -AllUsers -Name 'Microsoft.Copilot' -ErrorAction SilentlyContinue)
    if (-not $found.Count) { Say 'Copilot: not installed.'; return }
    foreach ($p in $found) {
        Remove-AppxPackage -Package $p.PackageFullName -AllUsers -ErrorAction Stop
        Say "Copilot: removed $($p.PackageFullName)."
    }
}
function Enable-Tune {
    $state = 'HKLM:\SOFTWARE\VitaMali\FirstLogon'
    if ((Get-ItemProperty -Path $state -Name Tune -ErrorAction SilentlyContinue).Tune) { return }
    $ps1 = Join-Path $env:SystemDrive 'VitaTools\Tune\VitaTune.ps1'
    if (-not (Test-Path -LiteralPath $ps1)) { Say 'Tune: VitaTune.ps1 is not in this image; Windows left as it is.'; return }
    $ErrorActionPreference = 'Continue'   # a service or task that refuses must not stop the rest
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ps1 -Mode apply 2>&1 | Out-Null
    $last = Get-Content (Join-Path $env:SystemDrive 'VitaTools\Tune\tune-log.txt') -Tail 1 -ErrorAction SilentlyContinue
    Say "Tune: Windows background trim applied ($last); log C:\VitaTools\Tune\tune-log.txt."
    if (-not (Test-Path -LiteralPath $state)) { New-Item -Path $state -Force | Out-Null }
    Set-ItemProperty -Path $state -Name Tune -Value 1 -Type DWord
}

# CPU idle power-down (firmware setup "CPU Idle States = Core power-down") needs
# the RK3576 timer HAL extension, which Windows only registers during its own
# setup: on at the very first boot it stops Windows with 0x5C. By the first
# real sign-in the extension is registered, so turn the option on here, once;
# it takes effect at the restart below (or the next one). Left alone when the
# extension is missing or the option is already set to something else.
function Enable-CpuIdle {
    $state = 'HKLM:\SOFTWARE\VitaMali\FirstLogon'
    if ((Get-ItemProperty -Path $state -Name CpuIdle -ErrorAction SilentlyContinue).CpuIdle) { return }
    $ext = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\OSExtensionDatabase\VEN_RKCP&DEV_0A40' -ErrorAction SilentlyContinue).HALExtension
    # The value names the DLL where Windows put it: System32 on older installs, the driver store on r7e.
    $dll = if ($ext) { $ext -replace '^\\SystemRoot\\', "$env:SystemRoot\" } else { $null }
    if (-not $dll -or -not (Test-Path -LiteralPath $dll)) { Say 'CPU idle: the timer HAL extension is not registered; CPU Idle States left off.'; return }
    Add-Type -Namespace Vita -Name Fw -MemberDefinition @'
[DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
public static extern uint GetFirmwareEnvironmentVariableExW(string name, string guid, byte[] value, uint size, out uint attributes);
[DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
public static extern bool SetFirmwareEnvironmentVariableExW(string name, string guid, byte[] value, uint size, uint attributes);
[DllImport("ntdll.dll")]
public static extern int RtlAdjustPrivilege(int privilege, bool enable, bool thread, out bool previous);
'@ -ErrorAction Stop
    $previous = $false
    [void][Vita.Fw]::RtlAdjustPrivilege(22, $true, $false, [ref]$previous)   # SeSystemEnvironmentPrivilege
    $guid = '{8B4F2E3D-AC5E-4F9B-C2D6-3E7E9F1B4D8C}'
    $value = New-Object byte[] 1
    $attributes = [uint32]0
    $got = [Vita.Fw]::GetFirmwareEnvironmentVariableExW('AcpiCpuIdleStates', $guid, $value, 1, [ref]$attributes)
    if ($got -eq 1 -and $value[0] -ne 0) {
        Say "CPU idle: CPU Idle States is already $($value[0]); left as it is."
    } elseif ([Vita.Fw]::SetFirmwareEnvironmentVariableExW('AcpiCpuIdleStates', $guid, [byte[]](1), 1, 7)) {
        Say 'CPU idle: CPU Idle States set to Core power-down; it takes effect at the next restart.'
    } else {
        Say "CPU idle: the firmware refused CPU Idle States (error $([Runtime.InteropServices.Marshal]::GetLastWin32Error())); left off."
        return
    }
    if (-not (Test-Path -LiteralPath $state)) { New-Item -Path $state -Force | Out-Null }
    Set-ItemProperty -Path $state -Name CpuIdle -Value 1 -Type DWord
}

try {
    # Mali started during Windows setup stalls the setup pages (r5b, December 3,
    # 2026), so wait for a real user's desktop (Wait-Desktop above): otherwise
    # leave the task in place and try again at the next sign-in.
    $why = Wait-Desktop
    if ($why) {
        Say $why
        exit 0
    }
    try { Enable-CpuIdle } catch { Say "CPU idle: $($_.Exception.Message)" }
    try { Add-WiFi } catch { Say "Wi-Fi: $($_.Exception.Message)" }
    try { Enable-Ssh } catch { Say "SSH: $($_.Exception.Message)" }
    $waited = [Diagnostics.Stopwatch]::StartNew()
    try { Enable-Tune } catch { Say "Tune: $($_.Exception.Message)" }
    try { Remove-Copilot } catch { Say "Copilot: $($_.Exception.Message)" }
    $state = 'HKLM:\SOFTWARE\VitaMali\FirstLogon'
    if (-not (Test-Path -LiteralPath $state)) { New-Item -Path $state -Force | Out-Null }
    $tries = [int](Get-ItemProperty -Path $state -Name Tries -ErrorAction SilentlyContinue).Tries + 1
    Set-ItemProperty -Path $state -Name Tries -Value $tries -Type DWord
    Say "Sign-in task, attempt $tries."
    if ($tries -gt 3) { Done 'Three attempts made; giving up. Run C:\VitaTools\Enable-VitaMali.cmd as administrator.' }

    $svc = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\maliwddm' -ErrorAction SilentlyContinue
    $dev = Get-PnpDevice -Class Display -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.FriendlyName -like '*Mali*' -and $_.Status -eq 'OK' }
    if ($dev) { Done "Mali is already running ($($dev.FriendlyName)); nothing to do." }

    # Let the first sign-in finish drawing its desktop before the display changes.
    # The trim above takes two to three minutes the first time and counts toward this wait.
    $rest = 90 - [int]$waited.Elapsed.TotalSeconds
    if ($rest -gt 0) { Start-Sleep -Seconds $rest }

    $restart = $false
    # The setup repair takes Mali out of the driver store and leaves its service
    # at Start=4; only turn it back on if its driver file is still there.
    $sys = $null
    if ($svc -and $svc.ImagePath) {
        $sys = $svc.ImagePath -replace '^\\SystemRoot\\', '' -replace '^\\\?\?\\', ''
        if (-not [IO.Path]::IsPathRooted($sys)) { $sys = Join-Path $env:SystemRoot $sys }
    }
    if ($svc -and $svc.Start -eq 4 -and $sys -and (Test-Path -LiteralPath $sys)) {
        Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\maliwddm' -Name Start -Value 3 -Type DWord
        Say 'Mali was installed but disabled; turned on (it loads at the next start).'
        $restart = $true
    } else {
        $inf = Join-Path $env:SystemDrive 'VitaTools\Mali\maliwddm.inf'
        if (-not (Test-Path -LiteralPath $inf)) { Done "$inf is missing." }
        # The Vita certificates are normally trusted during setup (unattend.xml specialize ->
        # VitaHardwareSetup.cmd). r7c ran without that and pnputil refused Mali's catalog, so trust them here too.
        Get-ChildItem (Join-Path $env:SystemDrive 'VitaTools\Certs') -Filter *.cer -ErrorAction SilentlyContinue | ForEach-Object {
            & certutil.exe -f -addstore Root $_.FullName | Out-Null
            & certutil.exe -f -addstore TrustedPublisher $_.FullName | Out-Null
        }
        # Mali starts over the running desktop; the screen can blink while it takes over.
        Say 'Installing the Mali graphics driver.'
        $out = & pnputil.exe /add-driver $inf /install 2>&1
        $code = $LASTEXITCODE
        $out | ForEach-Object { Say "   $_" }
        if ($code -ne 0 -and $code -ne 3010) { Say "pnputil returned $code; will try again at the next sign-in."; exit 0 }
        # 3010: Windows asks for a restart to finish. Otherwise Mali is already running.
        if ($code -eq 3010) { $restart = $true }
    }
    try { Restore-DisplayTimeouts 'first sign-in task finished' } catch { Say "Display hold: $($_.Exception.Message)" }
    Unregister-ScheduledTask -TaskName $task -TaskPath '\' -Confirm:$false -ErrorAction SilentlyContinue
    if ($restart) {
        Say 'Restarting in 60 seconds to load the graphics driver.'
        & shutdown.exe /r /t 60 /c 'The RG Vita Pro restarts in one minute to finish installing its graphics driver.'
    } else {
        Say 'Mali graphics driver running; no restart needed.'
    }
} catch {
    Say "FAILED: $($_.Exception.Message)"
}
exit 0
