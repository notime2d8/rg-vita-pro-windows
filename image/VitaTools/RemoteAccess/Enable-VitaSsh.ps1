# Enable-VitaSsh.ps1 - key-only SSH into the RG Vita Pro for testing from
# the Linux build host.
#
# Run as administrator, from the folder that holds vita_ed25519.pub (the
# public half of ~/.ssh/vita_ed25519 on the build host). It:
#   - installs OpenSSH Server if it is missing: from the OpenSSH-ARM64*.msi
#     in this folder when there is one (Microsoft's Win32-OpenSSH release,
#     no network needed), otherwise from Windows Update. On the spare card
#     Windows Update failed with 0x800f0950 (November 30),
#   - puts the key in administrators_authorized_keys, readable only by
#     Administrators and SYSTEM, as OpenSSH requires,
#   - turns password login off, so only that key gets in,
#   - starts sshd now and at every boot, with PowerShell as the shell,
#   - allows TCP 22 from the local subnet only,
#   - prints the user name and IPv4 addresses to connect to.
#
# Undo: Enable-VitaSsh.ps1 -Disable (stops sshd, sets it to Disabled and
# removes the firewall rule; the key file stays).
#
# Log: C:\VitaTools\VitaSsh.log
param([switch]$Disable)

$ErrorActionPreference = 'Stop'
$log = 'C:\VitaTools\VitaSsh.log'
New-Item -ItemType Directory -Force -Path (Split-Path $log) | Out-Null
function Say($text) {
    $line = '[{0}] {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $text
    Write-Host $line
    Add-Content -Path $log -Value $line
}

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
         ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { throw 'Run this as administrator (right-click, Run as administrator).' }

$ruleName = 'Vita SSH (local subnet)'

if ($Disable) {
    Stop-Service sshd -ErrorAction SilentlyContinue
    Set-Service sshd -StartupType Disabled -ErrorAction SilentlyContinue
    Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    Say 'sshd stopped and disabled; firewall rule removed.'
    return
}

$pub = Join-Path $PSScriptRoot 'vita_ed25519.pub'
if (-not (Test-Path $pub)) { throw "Missing $pub" }
$key = (Get-Content $pub -Raw).Trim()
if ($key -notmatch '^ssh-ed25519 \S+') { throw "$pub is not an ed25519 public key" }

# 1. OpenSSH Server.
if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) {
    $msi = Get-ChildItem -Path $PSScriptRoot -Filter 'OpenSSH-ARM64*.msi' -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($msi) {
        Say ('OpenSSH Server is not installed; installing {0} from this folder.' -f $msi.Name)
        $msiLog = 'C:\VitaTools\VitaSsh-msi.log'
        $msiArgs = '/i "{0}" /qn /norestart /l*v "{1}"' -f $msi.FullName, $msiLog
        $proc = Start-Process -FilePath 'msiexec.exe' -ArgumentList $msiArgs -Wait -PassThru
        if (($proc.ExitCode -ne 0) -and ($proc.ExitCode -ne 3010)) {
            throw ('msiexec failed with code {0}; see {1}' -f $proc.ExitCode, $msiLog)
        }
    } else {
        Say 'OpenSSH Server is not installed; installing it from Windows Update.'
        $cap = Get-WindowsCapability -Online | Where-Object Name -like 'OpenSSH.Server*' | Select-Object -First 1
        if (-not $cap) { throw 'No OpenSSH.Server capability offered; install it from Settings > Optional features.' }
        Add-WindowsCapability -Online -Name $cap.Name | Out-Null
    }
}
if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) { throw 'sshd still missing after the install.' }

# 2. First start creates C:\ProgramData\ssh\sshd_config and the host keys.
Set-Service sshd -StartupType Automatic
Start-Service sshd
Stop-Service sshd

$sshDir = Join-Path $env:ProgramData 'ssh'
$auth = Join-Path $sshDir 'administrators_authorized_keys'
Set-Content -Path $auth -Value $key -Encoding ascii
# Administrators (S-1-5-32-544) and SYSTEM (S-1-5-18) only, no inheritance;
# sshd ignores the file otherwise.
& icacls.exe $auth /inheritance:r /grant '*S-1-5-32-544:F' /grant '*S-1-5-18:F' | Out-Null
if ($LASTEXITCODE -ne 0) { throw "icacls failed ($LASTEXITCODE)" }
Say "Key installed in $auth"

# 3. Key-only. sshd uses the first value it reads for each keyword, so the
# settings go at the top, ahead of the shipped defaults.
$cfg = Join-Path $sshDir 'sshd_config'
$body = Get-Content $cfg | Where-Object { $_ -notmatch '^# Vita:' -and $_ -notmatch '^(PasswordAuthentication|PubkeyAuthentication|KbdInteractiveAuthentication) ' }
$top = @('# Vita: key-only login (Enable-VitaSsh.ps1)',
         'PubkeyAuthentication yes',
         'PasswordAuthentication no',
         'KbdInteractiveAuthentication no')
Set-Content -Path $cfg -Value ($top + $body) -Encoding ascii
if (-not (Select-String -Path $cfg -Pattern '^Match Group administrators' -Quiet)) {
    Say 'Warning: sshd_config has no "Match Group administrators" block; the key may not be used.'
}

# 4. PowerShell as the login shell.
$psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
New-Item -Path 'HKLM:\SOFTWARE\OpenSSH' -Force | Out-Null
New-ItemProperty -Path 'HKLM:\SOFTWARE\OpenSSH' -Name DefaultShell -Value $psExe -PropertyType String -Force | Out-Null

# 5. Firewall: TCP 22 from the local subnet only. The capability's own rule
# allows any address; it is narrowed to the local subnet as well.
Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue | Remove-NetFirewallRule
New-NetFirewallRule -DisplayName $ruleName -Direction Inbound -Protocol TCP -LocalPort 22 `
    -RemoteAddress LocalSubnet -Profile Any -Action Allow | Out-Null
Get-NetFirewallRule -Name 'OpenSSH-Server-In-TCP' -ErrorAction SilentlyContinue |
    Set-NetFirewallRule -RemoteAddress LocalSubnet
# The MSI adds its own inbound rule under a display name that starts with
# "OpenSSH"; narrow that one as well.
Get-NetFirewallRule -DisplayName 'OpenSSH*' -ErrorAction SilentlyContinue |
    Where-Object { $_.Direction -eq 'Inbound' } |
    Set-NetFirewallRule -RemoteAddress LocalSubnet

Start-Service sshd
Say ("sshd is {0}, start type {1}." -f (Get-Service sshd).Status, (Get-Service sshd).StartType)

$ips = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } |
    ForEach-Object { '{0} ({1})' -f $_.IPAddress, $_.InterfaceAlias }
Say ("Connect as: {0}" -f $env:USERNAME)
if ($ips) { $ips | ForEach-Object { Say "Address: $_" } }
else { Say 'No IPv4 address yet: connect Wi-Fi, then run ipconfig.' }
