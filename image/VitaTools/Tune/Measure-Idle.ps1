# Idle measurement in the same terms as the windows-switch table: run it about 15 minutes after
# boot, with nothing open, once before VitaTune and once after (and a restart).
#   powershell -NoProfile -ExecutionPolicy Bypass -File Measure-Idle.ps1 [-Out C:\VitaTools\Tune\idle.txt]
param([string]$Out = 'C:\VitaTools\Tune\idle.txt', [int]$Seconds = 60)
New-Item -ItemType Directory -Force -Path (Split-Path $Out) | Out-Null
$os = Get-CimInstance Win32_OperatingSystem
$boot = $os.LastBootUpTime
$exp = Get-Process explorer -ErrorAction SilentlyContinue | Sort-Object StartTime | Select-Object -First 1
$explorer = if ($exp) { [math]::Round(($exp.StartTime - $boot).TotalSeconds) } else { 'n/a' }
$c = Get-Counter -SampleInterval 1 -MaxSamples $Seconds -Counter @(
    '\Memory\Committed Bytes', '\Memory\Available MBytes',
    '\PhysicalDisk(_Total)\Disk Transfers/sec', '\Processor(_Total)\% Processor Time')
function Avg($path) { ($c.CounterSamples | Where-Object Path -like "*$path" | Measure-Object CookedValue -Average).Average }
$totalMb = [math]::Round($os.TotalVisibleMemorySize / 1024)
$line = '{0}  uptime {1} min  explorer after kernel {2} s  RAM in use {3} MB of {4}  commit {5} MB  processes {6}  running services {7}  disk transfers {8:N1}/s  CPU {9:N2} %' -f `
    (Get-Date -Format s), [math]::Round(((Get-Date) - $boot).TotalMinutes), $explorer,
    [math]::Round($totalMb - (Avg 'available mbytes')), $totalMb,
    [math]::Round((Avg 'committed bytes') / 1MB), (Get-Process).Count,
    (Get-Service | Where-Object Status -eq Running).Count,
    (Avg 'disk transfers/sec'), (Avg '% processor time')
Add-Content -Path $Out -Value $line
$line
