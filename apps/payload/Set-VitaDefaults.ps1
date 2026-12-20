[CmdletBinding(DefaultParameterSetName='Online')]
param(
    [Parameter(ParameterSetName='Offline', Mandatory=$true)][string]$OfflineRoot,
    [Parameter(ParameterSetName='User', Mandatory=$true)][switch]$UserDefaults,
    [Parameter(ParameterSetName='Online')][string]$VitaControlSource,
    # Review: no charge limit is seeded unless asked for (the owner's rule is
    # that VitaControl re-sends whatever the user chose; 85 was one user's choice).
    [Parameter(ParameterSetName='Online')][Parameter(ParameterSetName='Offline')][ValidateRange(50,99)][int]$ChargeLimit
)
$ErrorActionPreference = 'Stop'
$panel = 'NOEDID_50434B52_32303437_00000000_FFFFFFFF_0^3379E04A146443DF7354D4F98FBBCB8A'
# The same panel through Microsoft Basic Display (Windows setup, and any start
# without Mali). Key, landscape flipped and 175% as the owner set them by hand on
# the r5b card (December 3, 2026).
$basicPanel = 'MSNILNOEDID_1414_008D_FFFFFFFF_FFFFFFFF_0^030B4FCE00727AC1593E5B6FD18648D6'
$groups = @(
    @{ Sub='4f971e89-eebd-4455-a8de-9e59040e7347'; Setting='7648efa3-dd9c-4e3e-b566-50f929386280'; AC=4; DC=4 }
    @{ Sub='4f971e89-eebd-4455-a8de-9e59040e7347'; Setting='96996bc0-ad50-47ec-923b-6f41874dd9eb'; AC=3; DC=3 }
    @{ Sub='7516b95f-f776-4464-8c53-06167f40cc99'; Setting='3c0bc021-c8a8-4e07-a973-6b14cbcb2b7e'; AC=300; DC=180 }
    # Review: the sleep idle timer (238c9fa8.../29f6c1db...) is left at Windows' own
    # 15 / 10 minutes; nothing in the notes asks for it to be forced on every run.
)
$lm = [Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine','Registry64')
$users = [Microsoft.Win32.RegistryKey]::OpenBaseKey('Users','Registry64')
$cu = [Microsoft.Win32.RegistryKey]::OpenBaseKey('CurrentUser','Registry64')

function Set-Value($base, $path, $name, $value, $kind='DWord', [switch]$IfMissing) {
    $key = $base.CreateSubKey($path)
    try {
        if ($key.GetValueNames() -contains $name) {
            $original = $key.GetValue($name, $null, 'DoNotExpandEnvironmentNames')
            if ($IfMissing -or ($key.GetValueKind($name) -eq $kind -and $original -ceq $value)) { return }
        }
        $key.SetValue($name, $value, $kind)
        Write-Host "Set $($key.Name)\$name = $value"
    } finally { $key.Dispose() }
}
function Read-Value($base, $path, $name) {
    $key = $base.OpenSubKey($path)
    if ($key) { try { return $key.GetValue($name) } finally { $key.Dispose() } }
}
function Set-Profile($base, [string]$prefix) {
    if ($prefix) { $prefix += '\' }
    $tip = $prefix + 'Software\Microsoft\TabletTip\1.7'
    Set-Value $base $tip 'TouchKeyboardTapInvoke' 0
    Set-Value $base $tip 'EnableDesktopModeAutoInvoke' 0
    foreach ($id in $panel, $basicPanel) {
        Set-Value $base ($prefix + "Control Panel\Desktop\PerMonitorSettings\$id") 'DpiValue' 3 -IfMissing
    }
    # Custom scaling 230% (Settings > Display > Scale > Custom), the owner's choice of
    # December 19, 2026: it replaces the per-panel 175% above once the user signs in.
    $desk = $prefix + 'Control Panel\Desktop'
    Set-Value $base $desk 'LogPixels' 221
    Set-Value $base $desk 'Win8DpiScaling' 1
    # Animation effects and transparency effects off, as the owner set them in Settings
    # (December 19, 2026). The mask is the one Settings wrote with animations off.
    Set-Value $base $desk 'UserPreferencesMask' ([byte[]](0x90, 0x12, 0x07, 0x80, 0x10, 0x00, 0x00, 0x00)) 'Binary'
    Set-Value $base ($desk + '\WindowMetrics') 'MinAnimate' '0' 'String'
    Set-Value $base ($prefix + 'Software\Microsoft\Windows\CurrentVersion\Themes\Personalize') 'EnableTransparency' 0
    # Qt programs (DuckStation, ARMSX2, Dolphin, Azahar, Moonlight, VLC) at 0.6 of the 230%
    # above: the size the owner confirmed fits at 175% x 0.8 (their settings windows
    # overflow the 1920 x 1080 panel otherwise).
    Set-Value $base ($prefix + 'Environment') 'QT_SCALE_FACTOR' '0.6' 'String' -IfMissing
}
function Set-Panel($control) {
    $path = "$control\Control\GraphicsDrivers\Configuration\$panel"
    $mode = @{ 'PrimSurfSize.cx'=1080; 'PrimSurfSize.cy'=1920; Stride=4320; PixelFormat=21; ColorBasis=2 }
    $source = $mode.Clone()
    $source['Position.cx'] = 0
    $source['Position.cy'] = 0
    $source['CcdDbVersion'] = 4
    $target = $mode.Clone()
    $timing = @{
        Flags=0x01830b8f; VideoStandard=255; 'ActiveSize.cx'=1080; 'ActiveSize.cy'=1920
        'VSyncFreq.Numerator'=0x098ea7c0; 'VSyncFreq.Denominator'=0x0028c710
        'HSyncFreq.Numerator'=0x098ea7c0; 'HSyncFreq.Denominator'=0x550; PixelRate=0x098ea7c0
        ScanlineOrdering=1; Scaling=4; Rotation=2
        'VirtualRefreshRate.Numerator'=0x098ea7c0; 'VirtualRefreshRate.Denominator'=0x0028c710
        BoostRefreshRateMultiplier=1
        'DwmClipBox.left'=0; 'DwmClipBox.top'=0; 'DwmClipBox.right'=1080; 'DwmClipBox.bottom'=1920
    }
    foreach ($name in $timing.Keys) { $target[$name] = $timing[$name] }
    Set-Value $lm $path 'SetId' ($panel.Split('^')[0]) 'String' -IfMissing
    Set-Value $lm $path 'Timestamp' ([long]0x01dd81a7ad238fed) 'QWord' -IfMissing
    foreach ($name in $source.Keys) { Set-Value $lm "$path\00" $name $source[$name] -IfMissing }
    foreach ($name in $target.Keys) { Set-Value $lm "$path\00\00" $name $target[$name] -IfMissing }
    # Always: a key Windows made while Mali ran during setup held Rotation 1
    # (portrait, sideways on the Vita) on r5b, and -IfMissing kept it.
    Set-Value $lm "$path\00\00" 'Rotation' 2

    $path = "$control\Control\GraphicsDrivers\Configuration\$basicPanel"
    $source = @{ 'PrimSurfSize.cx'=1080; 'PrimSurfSize.cy'=1920; Stride=4320; PixelFormat=21; ColorBasis=3
                 'Position.cx'=0; 'Position.cy'=0; CcdDbVersion=4 }
    $target = @{
        Flags=0x01830f8f; VideoStandard=255; 'ActiveSize.cx'=1080; 'ActiveSize.cy'=1920
        'VSyncFreq.Numerator'=0xfffffffe; 'VSyncFreq.Denominator'=0xfffffffe
        'HSyncFreq.Numerator'=0xfffffffe; 'HSyncFreq.Denominator'=0xfffffffe; PixelRate=0xfffffffe
        ScanlineOrdering=1; Scaling=4
        'VirtualRefreshRate.Numerator'=0xfffffffe; 'VirtualRefreshRate.Denominator'=0xfffffffe
        BoostRefreshRateMultiplier=1; 'PrimSurfSize.cx'=1080; 'PrimSurfSize.cy'=1920; Stride=4320
        PixelFormat=21; ColorBasis=3
        'DwmClipBox.left'=0; 'DwmClipBox.top'=0; 'DwmClipBox.right'=1080; 'DwmClipBox.bottom'=1920
    }
    Set-Value $lm $path 'SetId' ($basicPanel.Split('^')[0]) 'String' -IfMissing
    Set-Value $lm $path 'Timestamp' ([long]0x01dd83108827b31f) 'QWord' -IfMissing
    foreach ($name in $source.Keys) { Set-Value $lm "$path\00" $name $source[$name] -IfMissing }
    foreach ($name in $target.Keys) { Set-Value $lm "$path\00\00" $name $target[$name] -IfMissing }
    Set-Value $lm "$path\00\00" 'Rotation' 2
}
# Windows Update stays on Windows 11 23H2 (December 7, 2026). 24H2 and later
# need ARMv8.1 and the RK3576's A72/A53 cores are ARMv8.0, so a feature update
# would leave a card that does not start. Windows Update's own drivers are
# kept out as well, so none of them replaces a Vita driver. Quality updates
# and updates asked for by hand still work. To undo: delete the four values.
function Set-UpdatePin($base, [string]$software) {
    $path = "$software\Policies\Microsoft\Windows\WindowsUpdate"
    Set-Value $base $path 'TargetReleaseVersion' 1
    Set-Value $base $path 'ProductVersion' 'Windows 11' 'String'
    Set-Value $base $path 'TargetReleaseVersionInfo' '23H2' 'String'
    Set-Value $base $path 'ExcludeWUDriversInQualityUpdate' 1
}
# OneDrive off by default (December 2, 2026; the owner's card had it done by
# C:\VitaTools\onedrive-off.ps1). Nothing is uninstalled: the policy keeps
# the sync app from running, and its sign-in start entries go (on a fresh
# image that is the Default profile's OneDriveSetup entry, so new accounts do
# not set it up at first sign-in). The deployment (deploy-vita-sd.cmd step 5)
# sets the policy and clears the Default profile offline as well. To turn it
# back on, delete the policy value and run OneDrive from the Start menu, or
# %SystemRoot%\SysWOW64\OneDriveSetup.exe for an account that never had it.
$oneDrivePolicy = 'SOFTWARE\Policies\Microsoft\Windows\OneDrive'
$oneDriveClsid = '{018D5C66-4533-4307-9B53-224DE2ED1FE6}'
function Remove-OneDriveStart($base, [string]$prefix) {
    # Run\OneDrive (set by the per-user OneDrive install) and, in the Default
    # profile, Run\OneDriveSetup (the per-user install at each new account's
    # first sign-in, which starts OneDrive); any OneDrive RunOnce entry.
    if ($prefix) { $prefix += '\' }
    foreach ($sub in 'Run', 'RunOnce') {
        $key = $base.OpenSubKey($prefix + "Software\Microsoft\Windows\CurrentVersion\$sub", $true)
        if (-not $key) { continue }
        try {
            foreach ($name in @($key.GetValueNames() | Where-Object { $_ -like '*OneDrive*' })) {
                $key.DeleteValue($name)
                Write-Host "Removed $($key.Name)\$name"
            }
        } finally { $key.Dispose() }
    }
}
function Hide-OneDriveTree($base, [string]$path) {
    # Explorer's navigation pane entry; only where the class is registered.
    $key = $base.OpenSubKey("$path\$oneDriveClsid", $true)
    if (-not $key) { return }
    try {
        if ($key.GetValue('System.IsPinnedToNameSpaceTree') -ne 0) {
            $key.SetValue('System.IsPinnedToNameSpaceTree', 0, 'DWord')
            Write-Host "Set $($key.Name)\System.IsPinnedToNameSpaceTree = 0"
        }
    } finally { $key.Dispose() }
}
function Set-OneDriveOffOnline {
    Set-Value $lm $oneDrivePolicy 'DisableFileSyncNGSC' 1
    $running = @(Get-Process OneDrive -ErrorAction SilentlyContinue)
    if ($running.Count) { $running | Stop-Process -Force -ErrorAction SilentlyContinue; Write-Host 'Stopped OneDrive.' }
    # Every loaded user hive (SIDs; their _Classes hives hold the Explorer entry).
    foreach ($name in $users.GetSubKeyNames()) {
        if ($name -like '*_Classes') { Hide-OneDriveTree $users "$name\CLSID" }
        else { Remove-OneDriveStart $users $name }
    }
    Hide-OneDriveTree $lm 'SOFTWARE\Classes\CLSID'
    Get-ScheduledTask -TaskName 'OneDrive*' -ErrorAction SilentlyContinue | Where-Object { $_.State -ne 'Disabled' } | ForEach-Object {
        $null = Disable-ScheduledTask -InputObject $_
        Write-Host "Disabled task $($_.TaskPath)$($_.TaskName)"
    }
}
function Invoke-Checked([string]$command, [string[]]$arguments) {
    & $command @arguments
    if ($LASTEXITCODE -ne 0) { throw "$command $($arguments -join ' ') returned $LASTEXITCODE" }
}
function Set-OfflinePower($control) {
    $plans = "$control\Control\Power\User\PowerSchemes"
    $key = $lm.OpenSubKey($plans)
    $schemes = @('381b4222-f694-41f0-9685-ff5bb260df2e')
    if ($key) {
        try { $schemes += @($key.GetSubKeyNames() | Where-Object { $_ -match '^[a-fA-F0-9-]{36}$' }) }
        finally { $key.Dispose() }
    }
    foreach ($scheme in ($schemes | Select-Object -Unique)) {
        foreach ($group in $groups) {
            $path = "$plans\$scheme\$($group.Sub)\$($group.Setting)"
            Set-Value $lm $path 'ACSettingIndex' $group.AC
            Set-Value $lm $path 'DCSettingIndex' $group.DC
        }
    }
}
function Set-OnlinePower {
    $answer = & powercfg.exe /getactivescheme
    if ($LASTEXITCODE -ne 0 -or "$answer" -notmatch '\b[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}\b') {
        throw "Cannot identify the active power scheme: $answer"
    }
    $active = $Matches[0]
    # Review: every scheme, not only the active one, so that choosing another
    # plan later cannot bring back "shut down on tap".
    $plans = 'SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes'
    # Only the plans powercfg /list shows. The registry also holds the power
    # mode overlay schemes, and powercfg refuses those ("Overlay scheme is
    # deprecated", then "Attempted to write to unsupported setting"): on r5b
    # (December 3, 2026) that stopped the whole defaults step.
    $schemes = @($active)
    $schemes += @((& powercfg.exe /list) | ForEach-Object {
        if ($_ -match '\b([0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12})\b') { $Matches[1] } })
    $changed = $false
    foreach ($scheme in ($schemes | Select-Object -Unique)) {
        foreach ($group in $groups) {
            $path = "$plans\$scheme\$($group.Sub)\$($group.Setting)"
            foreach ($source in 'AC','DC') {
                if ((Read-Value $lm $path "${source}SettingIndex") -ne $group[$source]) {
                    # The first-run display hold (deploy-vita-sd.cmd) sets the display
                    # timeout as a policy, and powercfg refuses a setting a policy
                    # holds ("Group policy override settings exist", December 11,
                    # 2026). The plan value goes into the registry instead and takes
                    # over when Vita-FirstLogon.ps1 ends the hold.
                    if ($null -ne (Read-Value $lm "SOFTWARE\Policies\Microsoft\Power\PowerSettings\$($group.Setting)" "${source}SettingIndex")) {
                        Set-Value $lm $path "${source}SettingIndex" $group[$source]
                        Write-Host "Power scheme $scheme $($group.Setting) $source set to $($group[$source]) in the registry (a policy holds it for now)"
                        continue
                    }
                    Invoke-Checked powercfg.exe @(('/set{0}valueindex' -f $source.ToLowerInvariant()),$scheme,$group.Sub,$group.Setting,$group[$source])
                    Write-Host "Set power scheme $scheme $($group.Setting) $source to $($group[$source])"
                    if ($scheme -eq $active) { $changed = $true }
                }
            }
        }
    }
    if ($changed) { Invoke-Checked powercfg.exe @('/setactive',$active) }
}
# Review: two tasks instead of one task with two actions. Task Scheduler runs
# actions one after another, so VitaControl waited for PowerShell at every
# sign-in; and the check is on a signature kept in the description, because
# Get-ScheduledTask reports a group principal by name, not by the SID given.
function Set-Task($name, $action, $signature) {
    $current = Get-ScheduledTask -TaskName $name -TaskPath '\' -ErrorAction SilentlyContinue
    if ($current -and $current.Description -eq $signature -and $current.State -ne 'Disabled') { return $false }
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew -Priority 4
    $principal = New-ScheduledTaskPrincipal -GroupId 'S-1-5-32-544' -RunLevel Highest
    $trigger = New-ScheduledTaskTrigger -AtLogOn
    Register-ScheduledTask -TaskName $name -TaskPath '\' -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Description $signature -Force | Out-Null
    Write-Host "Registered $name for interactive administrator logon."
    return $true
}
function Set-LogonTasks($exe) {
    $powershell = Join-Path $PSHOME powershell.exe
    $arguments = '-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -UserDefaults' -f $PSCommandPath
    $null = Set-Task 'VitaControl' (New-ScheduledTaskAction -Execute $exe -Argument '--background') "Vita background controls ($exe --background)"
    $null = Set-Task 'VitaUserDefaults' (New-ScheduledTaskAction -Execute $powershell -Argument $arguments) "Vita per-user defaults, once per user ($PSCommandPath)"
}
function With-Hives([hashtable]$hives, [scriptblock]$apply) {
    $loaded = [System.Collections.Generic.List[string]]::new()
    try {
        foreach ($name in $hives.Keys) {
            if (-not (Test-Path -LiteralPath $hives[$name] -PathType Leaf)) { throw "Missing hive $($hives[$name])" }
        }
        foreach ($name in $hives.Keys) {
            Invoke-Checked reg.exe @('load',"HKLM\$name",$hives[$name])
            $loaded.Add($name)
        }
        & $apply
    } finally {
        $failed = @()
        [GC]::Collect(); [GC]::WaitForPendingFinalizers()
        foreach ($name in $loaded) {
            & reg.exe unload "HKLM\$name"
            if ($LASTEXITCODE -ne 0) { $failed += $name }
        }
        if ($failed.Count) { throw "Hive unload failed: $($failed -join ', ')" }
    }
}

try {
    $prefix = 'VitaDefaults_' + [Guid]::NewGuid().ToString('N')
    if ($UserDefaults) {
        # Review: once per user. Forcing the two TabletTip values at every
        # sign-in undid a later choice in Settings > Typing > Touch keyboard.
        if ((Read-Value $cu 'Software\VitaControl' 'DefaultsApplied') -ne 1) {
            Set-Profile $cu ''
            Set-Value $cu 'Software\VitaControl' 'DefaultsApplied' 1
        }
        # DuckStation: our defaults for a user with no settings of their own.
        $duckSeed = Join-Path $env:ProgramFiles 'DuckStation\VitaDefaults'
        $duckUser = Join-Path $env:LOCALAPPDATA 'DuckStation'
        if ((Test-Path (Join-Path $duckSeed 'settings.ini')) -and -not (Test-Path (Join-Path $duckUser 'settings.ini'))) {
            New-Item -ItemType Directory $duckUser -Force | Out-Null
            Copy-Item (Join-Path $duckSeed '*') $duckUser -Recurse -Force
            Write-Host 'DuckStation defaults copied.'
        }
        # PPSSPP: the owner's settings (Vulkan, Vita button mapping) for a user with no
        # settings yet. installed.txt puts them in Documents\PPSSPP; the MAC address and
        # play history were left out, so PPSSPP makes its own.
        $ppSeed = Join-Path $env:ProgramFiles 'PPSSPP\VitaDefaults'
        $ppUser = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PPSSPP'
        if ((Test-Path (Join-Path $ppSeed 'PSP\SYSTEM\ppsspp.ini')) -and -not (Test-Path (Join-Path $ppUser 'PSP\SYSTEM\ppsspp.ini'))) {
            New-Item -ItemType Directory $ppUser -Force | Out-Null
            Copy-Item (Join-Path $ppSeed '*') $ppUser -Recurse -Force
            Write-Host 'PPSSPP defaults copied.'
        }
        # Dolphin: our defaults for a user with no settings yet: Vulkan (its default,
        # Direct3D 11, draws GameCube games wrongly on the Mali driver, 2026-12-18),
        # the owner's video settings and the Vita's GameCube pad and Wii remote mapping.
        $dolSeed = Join-Path $env:ProgramFiles 'Dolphin\VitaDefaults'
        $dolUser = Join-Path $env:APPDATA 'Dolphin Emulator'
        if ((Test-Path (Join-Path $dolSeed 'Config\Dolphin.ini')) -and -not (Test-Path (Join-Path $dolUser 'Config\Dolphin.ini'))) {
            New-Item -ItemType Directory $dolUser -Force | Out-Null
            Copy-Item (Join-Path $dolSeed '*') $dolUser -Recurse -Force
            Write-Host 'Dolphin defaults copied.'
        }
        # Azahar: our defaults (Vulkan, async shaders, Accurate multiplication off, VSync off, audio stretching on,
        # the Vita pad in Xbox mode mapped by button label) for a user with no settings yet.
        $azSeed = Join-Path $env:ProgramFiles 'Azahar\VitaDefaults'
        $azUser = Join-Path $env:APPDATA 'Azahar'
        if ((Test-Path (Join-Path $azSeed 'config\qt-config.ini')) -and -not (Test-Path (Join-Path $azUser 'config\qt-config.ini'))) {
            New-Item -ItemType Directory $azUser -Force | Out-Null
            Copy-Item (Join-Path $azSeed '*') $azUser -Recurse -Force
            Write-Host 'Azahar defaults copied.'
        }
        # Defender, once per user: real-time checks of game discs and emulator
        # caches cost about a core in games. The game folder and the emulators'
        # own folders are left out, and scans run at low priority, 20% CPU.
        # Real-time protection stays on for everything else.
        if ((Read-Value $cu 'Software\VitaControl' 'DefenderApplied') -ne 1) {
            try {
                $paths = 'D:\Roms', 'C:\Games\ARMSX2', (Join-Path $env:LOCALAPPDATA 'DuckStation'), (Join-Path $env:APPDATA 'Azahar'),
                    (Join-Path $env:APPDATA 'Dolphin Emulator'), (Join-Path $env:USERPROFILE 'Documents\Dolphin Emulator')
                Add-MpPreference -ExclusionPath $paths -ErrorAction Stop
                Set-MpPreference -EnableLowCpuPriority $true -ScanAvgCPULoadFactor 20 -ErrorAction Stop
                Set-Value $cu 'Software\VitaControl' 'DefenderApplied' 1
                Write-Host 'Defender: game and emulator folders excluded, scans at low priority.'
            } catch { Write-Host "Defender settings not applied: $($_.Exception.Message)" }
        }
    } elseif ($OfflineRoot) {
        $hives = @{
            "${prefix}_Sys"=(Join-Path $OfflineRoot 'Windows\System32\config\SYSTEM')
            "${prefix}_Soft"=(Join-Path $OfflineRoot 'Windows\System32\config\SOFTWARE')
            "${prefix}_Default"=(Join-Path $OfflineRoot 'Windows\System32\config\DEFAULT')
            "${prefix}_User"=(Join-Path $OfflineRoot 'Users\Default\NTUSER.DAT')
        }
        With-Hives $hives {
            $system = "${prefix}_Sys"
            $selectors = @((Read-Value $lm "$system\Select" 'Default'),(Read-Value $lm "$system\Select" 'Current'))
            $selectors = @($selectors | Where-Object { $_ -gt 0 } | Select-Object -Unique)
            if (-not $selectors.Count) { throw 'Offline SYSTEM hive has no Default or Current control set.' }
            foreach ($selector in $selectors) {
                $control = "$system\ControlSet{0:000}" -f [int]$selector
                Set-Panel $control
                Set-OfflinePower $control
            }
            if ($ChargeLimit) { Set-Value $lm "${prefix}_Soft\VitaControl" 'ChargeLimit' $ChargeLimit -IfMissing }
            Set-Value $lm "${prefix}_Soft\$($oneDrivePolicy -replace '^SOFTWARE\\','')" 'DisableFileSyncNGSC' 1
            Set-UpdatePin $lm "${prefix}_Soft"
            Set-Profile $lm "${prefix}_Default"
            Set-Profile $lm "${prefix}_User"
            Remove-OneDriveStart $lm "${prefix}_User"
        }
    } else {
        # A power plan error must not stop the panel, scale and VitaControl
        # settings below (r5b: it did); it is reported and the step still fails.
        $powerError = $null
        try { Set-OnlinePower } catch { $powerError = $_; Write-Host "Power settings: $($_.Exception.Message)" }
        Set-Panel 'SYSTEM\CurrentControlSet'
        Set-UpdatePin $lm 'SOFTWARE'
        # Display-off gate (VitaDisplayGate.h): touch, pad, motion sensor and
        # battery stop polling while the screen is off, so Modern Standby is not
        # held up (sleep hangs on December 8, 2026; passed blank and sleep with it
        # on the same evening). Read at device start, so it takes effect at the
        # next restart; a value the user set is kept. Only for installed drivers.
        foreach ($d in 'vitarmi','vitapad','vitaacc','vitabatt') {
            $svc = $lm.OpenSubKey("SYSTEM\CurrentControlSet\Services\$d")
            if ($svc) { $svc.Dispose(); Set-Value $lm "SYSTEM\CurrentControlSet\Services\$d\Parameters" 'DisplayGate' 1 -IfMissing }
        }
        Set-Profile $users '.DEFAULT'
        if ([Security.Principal.WindowsIdentity]::GetCurrent().User.Value -ne 'S-1-5-18') { Set-Profile $cu '' }
        $hives = @{}
        $hives[$prefix] = Join-Path $env:SystemDrive 'Users\Default\NTUSER.DAT'
        With-Hives $hives { Set-Profile $lm $prefix; Remove-OneDriveStart $lm $prefix }
        # Like the power plans: a OneDrive error is reported, the rest goes on.
        $oneDriveError = $null
        try { Set-OneDriveOffOnline } catch { $oneDriveError = $_; Write-Host "OneDrive: $($_.Exception.Message)" }
        if ($ChargeLimit) { Set-Value $lm 'SOFTWARE\VitaControl' 'ChargeLimit' $ChargeLimit -IfMissing }
        $exe = Join-Path $env:ProgramFiles 'VitaControl\VitaControl.exe'
        # Review: an installed VitaControl is replaced only when a source is
        # named (the copy beside the script only fills a missing install), and
        # the running copy is stopped first: its file is locked while it runs.
        $explicit = [bool]$VitaControlSource
        if (-not $VitaControlSource) { $VitaControlSource = Join-Path $PSScriptRoot VitaControl.exe }
        $installed = Test-Path -LiteralPath $exe -PathType Leaf
        $replaced = $false
        if ((Test-Path -LiteralPath $VitaControlSource -PathType Leaf) -and
            (-not $installed -or ($explicit -and
             (Get-FileHash -LiteralPath $VitaControlSource).Hash -ne (Get-FileHash -LiteralPath $exe).Hash))) {
            $running = @(Get-Process VitaControl -ErrorAction SilentlyContinue)
            if ($running.Count) { $running | Stop-Process -Force; Start-Sleep -Milliseconds 500 }
            New-Item -Path (Split-Path $exe) -ItemType Directory -Force | Out-Null
            Copy-Item -LiteralPath $VitaControlSource -Destination $exe -Force
            Write-Host "Installed $exe"
            $replaced = $running.Count -gt 0
        }
        if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw "VitaControl.exe is missing: $VitaControlSource" }
        # DXVK's 32-bit d3d9.dll and d3d8.dll beside it: VitaControl puts them in SysWOW64 at sign-in.
        $d3d = Join-Path (Split-Path $VitaControlSource) 'd3d9'
        if (Test-Path -LiteralPath $d3d) { Copy-Item -LiteralPath $d3d -Destination (Split-Path $exe) -Recurse -Force }
        Set-Value $lm 'SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\AppKey\7' 'ShellExecute' ('"{0}" --toggle' -f $exe) 'String'
        Set-LogonTasks $exe
        if ($replaced) { Start-ScheduledTask -TaskName VitaControl -TaskPath '\' }
        if ($powerError) { throw $powerError }
        if ($oneDriveError) { throw $oneDriveError }
    }
    Write-Host 'Vita defaults complete.'
} finally {
    $cu.Dispose()
    $users.Dispose()
    $lm.Dispose()
}
