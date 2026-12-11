# DSperate Launcher for the RG Vita Pro: pick a game and start it, and edit every DSperate setting.
# The settings come from dsperate-options.ini beside this script (DSperate's own commented default
# config), so every key DSperate documents shows up here with its help text. Values are written to
# %APPDATA%\DSperate\dsperate.ini (all games) or %APPDATA%\DSperate\games\<rom name>.ini (one game);
# an empty box removes the key, which puts DSperate's default back.
#   DSperate-Launcher.ps1 [-Rom <file>]   -Rom starts that game at once (the .nds file association)
param([string]$Rom)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -Namespace Vita -Name Dpi -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();'
[void][Vita.Dpi]::SetProcessDPIAware()
# The Vita's pad in Xbox mode, read through XInput for moving around the launcher.
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
namespace Vita {
// VitaControl's own on-screen keyboard: shown and hidden by posting its toggle message to the panel.
public static class Kb {
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string cls, string title);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr w);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr w, uint m, IntPtr wp, IntPtr lp);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern uint RegisterWindowMessage(string name);
    public static bool Visible() { IntPtr k = FindWindow("VitaControlKeyboard", null); return k != IntPtr.Zero && IsWindowVisible(k); }
    public static bool Show(bool on) {
        if (Visible() == on) return true;
        IntPtr p = FindWindow("VitaControlPanel", null); if (p == IntPtr.Zero) return false;
        return PostMessage(p, RegisterWindowMessage("VitaControl.Keyboard"), IntPtr.Zero, IntPtr.Zero);
    }
}
public static class Pad {
    [StructLayout(LayoutKind.Sequential)] struct State { public uint Packet; public ushort Buttons; public byte LT, RT; public short LX, LY, RX, RY; }
    [DllImport("xinput1_4.dll")] static extern uint XInputGetState(uint user, out State s);
    public const int Up = 1, Down = 2, Left = 4, Right = 8, Start = 0x10, Back = 0x20, LB = 0x100, RB = 0x200, A = 0x1000, B = 0x2000, X = 0x4000, Y = 0x8000;
    static int prev, held, ticks;
    // Buttons newly pressed since the last call; the d-pad and left stick repeat while held.
    public static int Poll() {
        int now = 0;
        for (uint i = 0; i < 4; i++) {
            State s;
            if (XInputGetState(i, out s) != 0) continue;
            now |= s.Buttons;
            if (s.LY > 16000) now |= Up; if (s.LY < -16000) now |= Down;
            if (s.LX < -16000) now |= Left; if (s.LX > 16000) now |= Right;
            break;
        }
        int edge = now & ~prev; prev = now;
        int dirs = now & 0xF;
        if (dirs == 0 || dirs != held) { held = dirs; ticks = 0; }
        else if (++ticks >= 8 && (ticks - 8) % 2 == 0) edge |= dirs;
        return edge;
    }
}
}
'@
[System.Windows.Forms.Application]::EnableVisualStyles()

$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$Exe = Join-Path $Here 'dsperate.exe'
$CfgDir = Join-Path $env:APPDATA 'DSperate'
$GlobalIni = Join-Path $CfgDir 'dsperate.ini'
$RunLog = Join-Path $CfgDir 'last-run.log'
$RomExt = '.nds', '.zip', '.dsi', '.srl', '.cia'
New-Item -ItemType Directory (Join-Path $CfgDir 'games') -Force | Out-Null
$Utf8 = New-Object System.Text.UTF8Encoding($false)

# ---- settings file access (same rules as DSperate's Config::load/store) ----
function Read-Ini([string]$path) {
    $kv = @{}
    if (-not (Test-Path -LiteralPath $path)) { return $kv }
    $sec = ''
    foreach ($raw in [IO.File]::ReadAllLines($path)) {
        $l = $raw.Trim()
        if ($l -eq '' -or $l[0] -eq '#' -or $l[0] -eq ';') { continue }
        if ($l -match '^\[(.+)\]$') { $sec = $Matches[1].Trim(); continue }
        $eq = $l.IndexOf('='); if ($eq -lt 0) { continue }
        $k = $l.Substring(0, $eq).Trim(); $v = $l.Substring($eq + 1).Trim()
        $m = [regex]::Match($v, '(^|[ \t])[#;]'); if ($m.Success) { $v = $v.Substring(0, $m.Index).Trim() }
        $kv["$sec.$k"] = $v
    }
    return $kv
}

# Sets (or, with an empty value, removes) section.key, keeping every other line.
function Set-IniValues([string]$path, [hashtable]$changes) {
    $lines = New-Object System.Collections.Generic.List[string]
    if (Test-Path -LiteralPath $path) { $lines.AddRange([string[]][IO.File]::ReadAllLines($path)) }
    foreach ($key in $changes.Keys) {
        $dot = $key.IndexOf('.'); $sec = $key.Substring(0, $dot); $name = $key.Substring($dot + 1); $val = $changes[$key]
        $start = -1; $end = $lines.Count
        for ($i = 0; $i -lt $lines.Count; $i++) {
            $t = $lines[$i].Trim()
            if ($t -match '^\[(.+)\]') {
                if ($start -ge 0) { $end = $i; break }
                if ($Matches[1].Trim() -eq $sec) { $start = $i }
            }
        }
        $found = -1
        if ($start -ge 0) {
            for ($i = $start + 1; $i -lt $end; $i++) {
                $t = $lines[$i].Trim()
                if ($t -eq '' -or $t[0] -eq '#' -or $t[0] -eq ';') { continue }
                $eq = $t.IndexOf('=')
                if ($eq -ge 0 -and $t.Substring(0, $eq).Trim() -eq $name) { $found = $i; break }
            }
        }
        if ($val -eq '') { if ($found -ge 0) { $lines.RemoveAt($found) }; continue }
        $entry = "$name = $val"
        if ($found -ge 0) { $lines[$found] = $entry }
        elseif ($start -lt 0) {
            if ($lines.Count -and $lines[$lines.Count - 1].Trim() -ne '') { $lines.Add('') }
            $lines.Add("[$sec]"); $lines.Add($entry)
        } else {
            $at = $end; while ($at -gt $start + 1 -and $lines[$at - 1].Trim() -eq '') { $at-- }
            $lines.Insert($at, $entry)
        }
    }
    $tmp = "$path.tmp"
    [IO.File]::WriteAllText($tmp, (($lines -join "`r`n") + "`r`n"), $Utf8)
    Move-Item -LiteralPath $tmp -Destination $path -Force
}

# ---- the option list, read from DSperate's documented default config ----
$Sections = [ordered]@{}
$sec = $null; $last = $null
foreach ($raw in [IO.File]::ReadAllLines((Join-Path $Here 'dsperate-options.ini'))) {
    if ($raw -match '^\[([a-z0-9_]+)\](?:\s+#\s?(.*))?') {
        $sec = $Matches[1]; $Sections[$sec] = [pscustomobject]@{ Note = "$($Matches[2])"; Options = New-Object System.Collections.ArrayList }; $last = $null; continue
    }
    if (-not $sec) { continue }
    if ($raw -match '^# ([a-z0-9_.]+) = ?(.*?)(?:\s{2,}# ?(.*))?$') {
        $last = [pscustomobject]@{ Key = "$sec.$($Matches[1])"; Name = $Matches[1]; Default = $Matches[2].Trim(); Help = "$($Matches[3])" }
        [void]$Sections[$sec].Options.Add($last); continue
    }
    if ($raw -match '^\s{2,}# ?(.*)$') {
        if ($last) { $last.Help += ' ' + $Matches[1].Trim() } elseif ($Sections[$sec].Note -ne '') { $Sections[$sec].Note += ' ' + $Matches[1].Trim() }
        continue
    }
    if ($raw -match '^# (.*)$' -and $raw -notmatch '^# ?[a-z0-9_.]+ =') { $Sections[$sec].Note += ' ' + $Matches[1].Trim() }
    $last = $null
}
# Read by DSperate but missing from its default file.
[void]$Sections['video'].Options.Insert(0, [pscustomobject]@{ Key = 'video.renderer'; Name = 'renderer'; Default = 'opengl'; Help = 'opengl | vulkan | software: how frames reach the screen. The launcher sets vulkan on the Vita.' })
$Titles = @{ ui = 'Menus'; user = 'Owner'; paths = 'Files'; loader = 'Game menu'; video = 'Video'; audio = 'Audio'; cart = 'Cartridge'; slot2 = 'GBA slot'; emu = 'Emulation'; keys = 'Keyboard'; pad = 'Controller'; hotkeys = 'Key hotkeys'; padhotkeys = 'Pad hotkeys'; cheevos = 'Achievements' }

function Get-Choices($opt) {
    $c = New-Object System.Collections.ArrayList
    $m = [regex]::Match($opt.Help, '^(?:\w+: )?([\w.]+(?: \| [\w.]+)+)')
    if ($m.Success) { foreach ($w in $m.Groups[1].Value -split ' \| ') { if ($w -and -not $c.Contains($w)) { [void]$c.Add($w) } } }
    if ($opt.Default -in 'true', 'false') { foreach ($w in 'true', 'false') { if (-not $c.Contains($w)) { [void]$c.Add($w) } } }
    if ($opt.Default -and $opt.Default -notmatch '^/path' -and -not $c.Contains($opt.Default)) { [void]$c.Insert(0, $opt.Default) }
    return , $c
}

# ---- first start on the Vita: games folder and full screen ----
if (-not (Test-Path -LiteralPath $GlobalIni) -and (Test-Path -LiteralPath $Exe)) {
    & $Exe --write-config $GlobalIni 2>$null | Out-Null
}
$g = Read-Ini $GlobalIni
$seed = @{}
if (-not $g['paths.games']) { $seed['paths.games'] = 'C:\Games\DS' }
if (-not $g['video.fullscreen']) { $seed['video.fullscreen'] = 'true' }
# Side by side fits the Vita's wide panel (top screen on the left, DSperate's default), drawn with Vulkan.
if (-not $g['video.layout']) { $seed['video.layout'] = 'horizontal' }
if (-not $g['video.renderer']) { $seed['video.renderer'] = 'vulkan' }
# The Vita's Menu button arrives as the Xbox Guide button, which XInput does not report to SDL: Select is the
# hotkey button instead (DSperate holds it back from the game while held; a tap alone still reaches the game).
if (-not $g['padhotkeys.modifier']) {
    $seed['padhotkeys.modifier'] = 'back'; $seed['padhotkeys.pause'] = 'mod+start'; $seed['padhotkeys.quit'] = 'mod+leftstick'
    $seed['padhotkeys.layout_next'] = 'mod+x'; $seed['padhotkeys.layout_prev'] = 'none'; $seed['padhotkeys.screen_swap'] = 'mod+y'
}
# The Vita's face buttons are labelled the Nintendo way and its Xbox mode sends each label as the Xbox button of
# that letter; DSperate's defaults go by position (DS A = the pad's east button), which swapped A/B and X/Y.
if (-not ($g.ContainsKey('pad.a') -or $g.ContainsKey('pad.b') -or $g.ContainsKey('pad.x') -or $g.ContainsKey('pad.y'))) {
    foreach ($b in 'a', 'b', 'x', 'y') { $seed["pad.$b"] = $b }
}
if ($seed.Count) { Set-IniValues $GlobalIni $seed }
$GamesDir = (Read-Ini $GlobalIni)['paths.games']
if ($GamesDir) { New-Item -ItemType Directory $GamesDir -Force -ErrorAction SilentlyContinue | Out-Null }

function Start-Game([string]$path) {
    if (-not (Test-Path -LiteralPath $Exe)) { [System.Windows.Forms.MessageBox]::Show("dsperate.exe is not in $Here."); return }
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = "$env:ComSpec"
    # No console window; DSperate's messages go to last-run.log for bug reports.
    $psi.Arguments = '/d /s /c ""' + $Exe + '" "' + $path + '" > "' + $RunLog + '" 2>&1"'
    $psi.WorkingDirectory = $Here; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    # SDL's raw HID routes take the Vita's Xbox mode for a real Xbox One pad and misread every button past A/B;
    # XInput reads it right (as the launcher's own navigation does), so SDL gets only XInput.
    foreach ($h in 'SDL_JOYSTICK_RAWINPUT', 'SDL_JOYSTICK_HIDAPI', 'SDL_JOYSTICK_WGI', 'SDL_JOYSTICK_GAMEINPUT') { $psi.EnvironmentVariables[$h] = '0' }
    $psi.EnvironmentVariables['SDL_XINPUT_ENABLED'] = '1'
    return [System.Diagnostics.Process]::Start($psi)
}

if ($Rom) { $p = Start-Game $Rom; exit 0 }

# ---- window ----
$dpi = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero).DpiX / 96.0
$Font = New-Object System.Drawing.Font('Segoe UI', 11)
$Bold = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)
$Small = New-Object System.Drawing.Font('Segoe UI', 9)
$Big = New-Object System.Drawing.Font('Segoe UI', 14)
$form = New-Object System.Windows.Forms.Form
$form.Text = 'DSperate'; $form.Font = $Font; $form.WindowState = 'Maximized'; $form.AutoScaleMode = 'Dpi'
$ico = Join-Path $Here 'DSperate.ico'
if (Test-Path -LiteralPath $ico) { $form.Icon = New-Object System.Drawing.Icon($ico) } elseif (Test-Path -LiteralPath $Exe) { try { $form.Icon = [System.Drawing.Icon]::ExtractAssociatedIcon($Exe) } catch {} }
$tabs = New-Object System.Windows.Forms.TabControl; $tabs.Dock = 'Fill'; $tabs.Padding = New-Object System.Drawing.Point(14, 8)
$form.Controls.Add($tabs)

# Games page
$tpGames = New-Object System.Windows.Forms.TabPage 'Games'; $tabs.TabPages.Add($tpGames)
$gl = New-Object System.Windows.Forms.TableLayoutPanel; $gl.Dock = 'Fill'; $gl.ColumnCount = 1; $gl.RowCount = 3
[void]$gl.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('AutoSize')))
[void]$gl.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 100)))
[void]$gl.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('AutoSize')))
$tpGames.Controls.Add($gl)
$top = New-Object System.Windows.Forms.FlowLayoutPanel; $top.AutoSize = $true; $top.Dock = 'Fill'; $top.WrapContents = $true
$lblDir = New-Object System.Windows.Forms.Label; $lblDir.AutoSize = $true; $lblDir.Margin = New-Object System.Windows.Forms.Padding(4, 12, 8, 4)
$btnDir = New-Object System.Windows.Forms.Button; $btnDir.Text = 'Change folder...'; $btnDir.AutoSize = $true; $btnDir.Padding = New-Object System.Windows.Forms.Padding(8, 4, 8, 4)
$btnRef = New-Object System.Windows.Forms.Button; $btnRef.Text = 'Refresh'; $btnRef.AutoSize = $true; $btnRef.Padding = $btnDir.Padding
$top.Controls.AddRange(@($lblDir, $btnDir, $btnRef)); $gl.Controls.Add($top, 0, 0)
$list = New-Object System.Windows.Forms.ListBox; $list.Dock = 'Fill'; $list.Font = $Big; $list.IntegralHeight = $false
$gl.Controls.Add($list, 0, 1)
$bottom = New-Object System.Windows.Forms.FlowLayoutPanel; $bottom.AutoSize = $true; $bottom.Dock = 'Fill'
$btnPlay = New-Object System.Windows.Forms.Button; $btnPlay.Text = 'Play'; $btnPlay.Font = $Big; $btnPlay.AutoSize = $true; $btnPlay.Padding = New-Object System.Windows.Forms.Padding(30, 6, 30, 6)
$btnGameSet = New-Object System.Windows.Forms.Button; $btnGameSet.Text = 'Settings for this game'; $btnGameSet.Font = $Big; $btnGameSet.AutoSize = $true; $btnGameSet.Padding = $btnPlay.Padding
$lblHint = New-Object System.Windows.Forms.Label; $lblHint.AutoSize = $true; $lblHint.Font = $Small; $lblHint.Margin = New-Object System.Windows.Forms.Padding(8, 16, 4, 4)
$lblHint.Text = 'Pad: A play, X this game''s settings, Y refresh, L1/R1 pages. Pad must be in Xbox mode (hold Menu + Select + Start 2 s). In a game, hold Select and press: Start pause menu, L3 quit, R1/L1 save/load state, Right/Left state slot, X layout, Y swap screens, R2 fast forward.'
$bottom.Controls.AddRange(@($btnPlay, $btnGameSet, $lblHint)); $gl.Controls.Add($bottom, 0, 2)
$form.AcceptButton = $btnPlay

function Update-Games {
    $script:GamesDir = (Read-Ini $GlobalIni)['paths.games']
    $lblDir.Text = if ($GamesDir) { "Games folder: $GamesDir" } else { 'Games folder: not set' }
    $list.Items.Clear()
    if ($GamesDir -and (Test-Path -LiteralPath $GamesDir)) {
        Get-ChildItem -LiteralPath $GamesDir -File | Where-Object { $RomExt -contains $_.Extension.ToLower() } | Sort-Object Name |
            ForEach-Object { [void]$list.Items.Add($_.Name) }
    }
    if ($list.Items.Count) { $list.SelectedIndex = 0 } else { [void]$list.Items.Add('(No games. Copy .nds or .zip files to the games folder, then Refresh.)') }
}
function Get-SelectedRom {
    if (-not $GamesDir -or $list.SelectedItem -eq $null) { return $null }
    $p = Join-Path $GamesDir $list.SelectedItem
    if (Test-Path -LiteralPath $p) { return $p } else { return $null }
}
$btnRef.Add_Click({ Update-Games })
$btnDir.Add_Click({
    $d = New-Object System.Windows.Forms.FolderBrowserDialog; $d.Description = 'Folder with your DS games'
    if ($GamesDir -and (Test-Path -LiteralPath $GamesDir)) { $d.SelectedPath = $GamesDir }
    if ($d.ShowDialog($form) -eq 'OK') { Set-IniValues $GlobalIni @{ 'paths.games' = $d.SelectedPath }; Update-Games; Reset-SettingTabs }
})
$play = {
    $r = Get-SelectedRom; if (-not $r) { return }
    $p = Start-Game $r
    if ($p) { $form.WindowState = 'Minimized'; $p.EnableRaisingEvents = $true; $p.SynchronizingObject = $form; $p.Add_Exited({ $form.WindowState = 'Maximized'; $form.Activate() }) }
}
$btnPlay.Add_Click($play); $list.Add_DoubleClick($play)

# Settings pages: one per section of the config, filled when first shown.
$TargetBox = New-Object System.Windows.Forms.ComboBox; $TargetBox.DropDownStyle = 'DropDownList'; $TargetBox.Font = $Font; $TargetBox.Width = [int](520 * $dpi)
$script:Target = $GlobalIni; $script:Edits = @{}; $script:Loaded = Read-Ini $GlobalIni; $script:Initial = @{}
function Get-GameIni([string]$rom) {
    $b = [IO.Path]::GetFileNameWithoutExtension($rom); return (Join-Path (Join-Path $CfgDir 'games') "$b.ini")
}
function Set-Targets([string]$rom) {
    $TargetBox.Items.Clear(); [void]$TargetBox.Items.Add('All games')
    if ($rom) { [void]$TargetBox.Items.Add("Only $([IO.Path]::GetFileName($rom))"); $script:TargetRom = $rom }
    $TargetBox.SelectedIndex = if ($rom) { 1 } else { 0 }
}
function Reset-SettingTabs {
    $script:Edits = @{}; $script:Initial = @{}; $script:GlobalCache = $null
    $script:Target = if ($TargetBox.SelectedIndex -eq 1) { Get-GameIni $TargetRom } else { $GlobalIni }
    $script:Loaded = Read-Ini $Target
    foreach ($tp in @($tabs.TabPages)) { if ($tp.Tag) { $tp.Controls.Clear(); $tp.Tag.Built = $false } }
    if ($tabs.SelectedTab.Tag) { Build-Tab $tabs.SelectedTab }
}
function Build-Tab($tp) {
    # Fixed positions, not layout panels: those took seconds per tab on the Vita.
    if ($tp.Tag.Built) { return }; $tp.Tag.Built = $true
    $s = $Sections[$tp.Tag.Section]
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    $tp.SuspendLayout()
    $panel = New-Object System.Windows.Forms.Panel; $panel.Dock = 'Fill'; $panel.AutoScroll = $true
    $bar = New-Object System.Windows.Forms.Panel; $bar.Dock = 'Top'; $bar.Height = [int](52 * $dpi)
    $lt = New-Object System.Windows.Forms.Label; $lt.Text = 'Settings for:'; $lt.AutoSize = $true; $lt.Location = New-Object System.Drawing.Point([int](6 * $dpi), [int](14 * $dpi))
    $TargetBox.Location = New-Object System.Drawing.Point([int](120 * $dpi), [int](10 * $dpi))
    $save = New-Object System.Windows.Forms.Button; $save.Text = 'Save'; $save.Size = New-Object System.Drawing.Size([int](110 * $dpi), [int](36 * $dpi))
    $save.Location = New-Object System.Drawing.Point([int](660 * $dpi), [int](8 * $dpi)); $save.Add_Click({ Save-Edits })
    $padHint = New-Object System.Windows.Forms.Label; $padHint.Font = $Small; $padHint.AutoSize = $true; $padHint.Location = New-Object System.Drawing.Point([int](790 * $dpi), [int](16 * $dpi))
    $padHint.Text = 'Pad: L1/R1 page   Up/Down setting   Left/Right change   Start save   B games'
    $bar.Controls.AddRange(@($lt, $TargetBox, $save, $padHint))
    $w = [Math]::Max([int](600 * $dpi), $tabs.ClientSize.Width - [int](50 * $dpi))
    $x0 = [int](8 * $dpi); $xc = [int](300 * $dpi); $cw = [int](400 * $dpi); $y = [int](6 * $dpi)
    $ctls = New-Object System.Collections.ArrayList; $tp.Tag.Combos = New-Object System.Collections.ArrayList
    $measure = { param($text, $font, $width) [System.Windows.Forms.TextRenderer]::MeasureText($text, $font, (New-Object System.Drawing.Size($width, 0)), [System.Windows.Forms.TextFormatFlags]::WordBreak).Height }
    if ($s.Note.Trim()) {
        $n = New-Object System.Windows.Forms.Label; $n.Text = $s.Note.Trim(); $n.Font = $Small
        $n.SetBounds($x0, $y, $w, (& $measure $n.Text $Small $w) + 4); [void]$ctls.Add($n); $y += $n.Height + [int](8 * $dpi)
    }
    foreach ($o in $s.Options) {
        $k = New-Object System.Windows.Forms.Label; $k.Text = $o.Name; $k.Font = $Bold; $k.AutoSize = $true; $k.Location = New-Object System.Drawing.Point($x0, ($y + [int](4 * $dpi)))
        $cb = New-Object System.Windows.Forms.ComboBox; $cb.DropDownStyle = 'DropDown'; $cb.Tag = $o.Key
        $cb.SetBounds($xc, $y, $cw, 0)
        $ch = Get-Choices $o
        if (-not $Initial.ContainsKey($o.Key)) { $Initial[$o.Key] = Get-Effective $o }
        $val = if ($Edits.ContainsKey($o.Key)) { $Edits[$o.Key] } else { $Initial[$o.Key] }
        # Every box is a pick-only list: a text box under focus brings up Windows' touch keyboard (and the pad
        # moves focus). Typed values (paths, key names, numbers, lists) go through the Edit button.
        $cb.DropDownStyle = 'DropDownList'
        $free = $ch.Count -lt 2
        if ($val -and -not $ch.Contains($val)) { [void]$ch.Add($val) }
        if (-not $ch.Contains('')) { [void]$ch.Insert(0, '') }
        $cb.Items.AddRange([object[]]$ch)
        $cb.SelectedItem = [string]$val
        $cb.Add_SelectedIndexChanged({ param($sender) $script:Edits[$sender.Tag] = ([string]$sender.SelectedItem).Trim() })
        [void]$ctls.Add($k); [void]$ctls.Add($cb); [void]$tp.Tag.Combos.Add($cb)
        $bx = $xc + $cw + [int](8 * $dpi)
        if ($free -or $o.Key -like 'paths.*') {
            $ed = New-Object System.Windows.Forms.Button; $ed.Text = 'Edit...'; $ed.Tag = $cb
            $ed.SetBounds($bx, ($y - 1), [int](90 * $dpi), ($cb.Height + 2)); $bx += [int](98 * $dpi)
            $ed.Add_Click({ param($sender) $v = Read-Text $sender.Tag; if ($v -ne $null) { Set-ComboValue $sender.Tag $v } })
            [void]$ctls.Add($ed)
        }
        if ($o.Key -like 'paths.*') {
            $br = New-Object System.Windows.Forms.Button; $br.Text = 'Browse...'; $br.Tag = $cb
            $br.SetBounds($bx, ($y - 1), [int](110 * $dpi), ($cb.Height + 2))
            if ($o.Default -notmatch '\.[a-z]{2,4}$' -or $o.Help -match 'or a directory') {
                $br.Add_Click({ param($sender) $d = New-Object System.Windows.Forms.FolderBrowserDialog; if ($d.ShowDialog($form) -eq 'OK') { Set-ComboValue $sender.Tag $d.SelectedPath } })
            } else {
                $br.Add_Click({ param($sender) $d = New-Object System.Windows.Forms.OpenFileDialog; if ($d.ShowDialog($form) -eq 'OK') { Set-ComboValue $sender.Tag $d.FileName } })
            }
            [void]$ctls.Add($br)
        }
        $y += $cb.Height + [int](2 * $dpi)
        $def = if ($o.Default -and $o.Default -notmatch '^/path') { $o.Default } else { '(empty)' }
        $h = New-Object System.Windows.Forms.Label; $h.Font = $Small; $h.ForeColor = [System.Drawing.Color]::DimGray
        $h.Text = "Default: $def.  $($o.Help.Trim())"
        $h.SetBounds($x0, $y, $w, (& $measure $h.Text $Small $w) + 2); [void]$ctls.Add($h)
        $y += $h.Height + [int](12 * $dpi)
    }
    $panel.Controls.AddRange([System.Windows.Forms.Control[]]$ctls.ToArray())
    $tp.Controls.Add($panel); $tp.Controls.Add($bar)
    $tp.ResumeLayout()
    $form.Cursor = [System.Windows.Forms.Cursors]::Default
}
function Set-ComboValue($cb, [string]$v) {
    $v = $v.Trim(); if (-not $cb.Items.Contains($v)) { [void]$cb.Items.Add($v) }; $cb.SelectedItem = $v
}
# A small window with one text box, for values typed in. The box is read-only to Windows, so Windows' touch
# keyboard (which came up and froze) is never invoked for it; keys are put in by hand, and VitaControl's
# keyboard is opened for it.
function Read-Text($cb) {
    $d = New-Object System.Windows.Forms.Form; $d.Text = [string]$cb.Tag; $d.Font = $Font; $d.FormBorderStyle = 'FixedDialog'
    $d.StartPosition = 'CenterParent'; $d.MinimizeBox = $false; $d.MaximizeBox = $false
    $d.ClientSize = New-Object System.Drawing.Size([int](700 * $dpi), [int](110 * $dpi))
    $t = New-Object System.Windows.Forms.TextBox; $t.Text = [string]$cb.SelectedItem; $t.SetBounds([int](10 * $dpi), [int](12 * $dpi), [int](680 * $dpi), 0)
    $ok = New-Object System.Windows.Forms.Button; $ok.Text = 'OK'; $ok.DialogResult = 'OK'; $ok.SetBounds([int](480 * $dpi), [int](60 * $dpi), [int](100 * $dpi), [int](38 * $dpi))
    $no = New-Object System.Windows.Forms.Button; $no.Text = 'Cancel'; $no.DialogResult = 'Cancel'; $no.SetBounds([int](590 * $dpi), [int](60 * $dpi), [int](100 * $dpi), [int](38 * $dpi))
    $t.ReadOnly = $true; $t.BackColor = [System.Drawing.SystemColors]::Window
    $t.Add_KeyPress({ param($sender, $e)
        $i = $sender.SelectionStart; $n = $sender.SelectionLength; $txt = $sender.Text
        if ($e.KeyChar -eq [char]8) {
            if ($n) { $sender.Text = $txt.Remove($i, $n) } elseif ($i -gt 0) { $sender.Text = $txt.Remove($i - 1, 1); $i-- }
            $sender.SelectionStart = $i; $e.Handled = $true
        } elseif (-not [char]::IsControl($e.KeyChar)) {
            $sender.Text = $txt.Remove($i, $n).Insert($i, [string]$e.KeyChar); $sender.SelectionStart = $i + 1; $e.Handled = $true
        }
    })
    $t.Add_KeyDown({ param($sender, $e)
        if ($e.KeyCode -eq 'Delete') {
            $i = $sender.SelectionStart; $n = [Math]::Max(1, $sender.SelectionLength)
            if ($i -lt $sender.Text.Length) { $sender.Text = $sender.Text.Remove($i, [Math]::Min($n, $sender.Text.Length - $i)); $sender.SelectionStart = $i }
            $e.Handled = $true
        } elseif ($e.Control -and $e.KeyCode -eq 'V' -and [System.Windows.Forms.Clipboard]::ContainsText()) {
            $i = $sender.SelectionStart; $sender.Text = $sender.Text.Remove($i, $sender.SelectionLength).Insert($i, [System.Windows.Forms.Clipboard]::GetText().Trim())
            $e.Handled = $true
        }
    })
    $lk = New-Object System.Windows.Forms.Label; $lk.Font = $Small; $lk.AutoSize = $true; $lk.Location = New-Object System.Drawing.Point([int](10 * $dpi), [int](68 * $dpi))
    $lk.Text = 'Keyboard: Menu + L1 if it is not showing'
    $d.Controls.AddRange(@($t, $ok, $no, $lk)); $d.AcceptButton = $ok; $d.CancelButton = $no
    $d.Add_Shown({ $t.Focus() | Out-Null; $t.SelectionStart = $t.Text.Length; [void][Vita.Kb]::Show($true) })
    $r = $d.ShowDialog($form)
    [void][Vita.Kb]::Show($false)
    if ($r -eq 'OK') { return $t.Text } else { return $null }
}
# What a box shows: this file's value, else (one game) the all-games value, else DSperate's default.
function Get-Effective($o) {
    if ($Loaded.ContainsKey($o.Key)) { return $Loaded[$o.Key] }
    if ($Target -ne $GlobalIni) { $g = Read-IniCached; if ($g.ContainsKey($o.Key)) { return $g[$o.Key] } }
    if ($o.Default -match '^/path') { return '' } else { return $o.Default }
}
function Read-IniCached { if (-not $script:GlobalCache) { $script:GlobalCache = Read-Ini $GlobalIni }; return $script:GlobalCache }
# Only boxes changed from what they showed are written. In the all-games file the default value (or an
# empty box) removes the key, so DSperate's own default applies; in a game's file an empty box removes it.
function Save-Edits {
    $ch = @{}
    foreach ($k in @($Edits.get_Keys())) {
        if ($Edits[$k] -eq $Initial[$k]) { continue }
        $v = $Edits[$k]
        if ($Target -eq $GlobalIni) { $o = $Options[$k]; if ($o -and $v -eq $o.Default) { $v = '' } }
        $ch[$k] = $v
    }
    if (-not $ch.Count) { return }
    try { Set-IniValues $Target $ch } catch { [System.Windows.Forms.MessageBox]::Show("Could not save: $_"); return }
    foreach ($k in $ch.Keys) { $Initial[$k] = $Edits[$k] }
    $script:Loaded = Read-Ini $Target; $script:Edits = @{}; $script:GlobalCache = $null
    if ($ch.ContainsKey('paths.games') -and $Target -eq $GlobalIni) { Update-Games }
}
$Options = @{}; foreach ($sec in @($Sections.get_Values())) { foreach ($o in $sec.Options) { $Options[$o.Key] = $o } }
# Not .Keys: [keys] is a section name.
foreach ($name in @($Sections.get_Keys())) {
    $title = if ($Titles[$name]) { $Titles[$name] } else { $name }
    $tp = New-Object System.Windows.Forms.TabPage; $tp.Text = [string]$title
    $tp.Tag = [pscustomobject]@{ Section = $name; Built = $false; Combos = $null }
    $tabs.TabPages.Add($tp)
}
$tabs.Add_Selecting({ param($sender, $e) if ($Edits.Count -and $e.TabPage -eq $tpGames) { Save-Edits } })
$tabs.Add_SelectedIndexChanged({ if ($tabs.SelectedTab.Tag) { Build-Tab $tabs.SelectedTab } })
$TargetBox.Add_SelectionChangeCommitted({ Save-Edits; Reset-SettingTabs })
$btnGameSet.Add_Click({ $r = Get-SelectedRom; if (-not $r) { return }; Save-Edits; Set-Targets $r; Reset-SettingTabs; $tabs.SelectedIndex = 1 })
$form.Add_FormClosing({ Save-Edits })
function Move-Setting([int]$step) {
    $c = $tabs.SelectedTab.Tag.Combos; if (-not $c -or -not $c.Count) { return }
    $i = $c.IndexOf($form.ActiveControl); $i = if ($i -lt 0) { 0 } else { [Math]::Max(0, [Math]::Min($c.Count - 1, $i + $step)) }
    $c[$i].Focus() | Out-Null; $c[$i].Parent.ScrollControlIntoView($c[$i])
}
function Step-Value([int]$step) {
    $cb = $form.ActiveControl
    if ($cb -isnot [System.Windows.Forms.ComboBox] -or $cb -eq $TargetBox -or -not $cb.Items.Count) { return }
    $i = $cb.SelectedIndex; $i = if ($i -lt 0) { 0 } else { ($i + $step + $cb.Items.Count) % $cb.Items.Count }
    $cb.SelectedIndex = $i
}
$padTimer = New-Object System.Windows.Forms.Timer; $padTimer.Interval = 50
$padTimer.Add_Tick({
    $e = [Vita.Pad]::Poll()
    # Nothing while a game has the pad (the launcher is minimised) or another window is in front.
    if (-not $e -or $form.WindowState -eq 'Minimized' -or [System.Windows.Forms.Form]::ActiveForm -ne $form) { return }
    $P = [Vita.Pad]
    if ($e -band $P::LB) { $tabs.SelectedIndex = ($tabs.SelectedIndex + $tabs.TabCount - 1) % $tabs.TabCount; return }
    if ($e -band $P::RB) { $tabs.SelectedIndex = ($tabs.SelectedIndex + 1) % $tabs.TabCount; return }
    if ($tabs.SelectedTab -eq $tpGames) {
        if ($list.Items.Count) {
            if ($e -band $P::Up) { $list.SelectedIndex = [Math]::Max(0, $list.SelectedIndex - 1) }
            if ($e -band $P::Down) { $list.SelectedIndex = [Math]::Min($list.Items.Count - 1, $list.SelectedIndex + 1) }
        }
        if ($e -band $P::A) { & $play } elseif ($e -band $P::X) { $btnGameSet.PerformClick() } elseif ($e -band $P::Y) { Update-Games }
    } else {
        if ($e -band $P::Up) { Move-Setting -1 } elseif ($e -band $P::Down) { Move-Setting 1 }
        if ($e -band $P::Left) { Step-Value -1 } elseif ($e -band $P::Right) { Step-Value 1 }
        if ($e -band $P::Start) { Save-Edits }
        if ($e -band $P::B) { Save-Edits; $tabs.SelectedTab = $tpGames; $list.Focus() | Out-Null }
    }
})
$tabs.Add_SelectedIndexChanged({ if ($tabs.SelectedTab.Tag) { Move-Setting 0 } })
$padTimer.Start()
Set-Targets $null
Update-Games
[void]$form.ShowDialog()
