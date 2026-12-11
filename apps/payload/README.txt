RG Vita Pro - Windows 11 Home (deployment image r7, December 2026)
==================================================================

What this image sets up by itself
- Drivers for the panel, touch, controls, audio, battery and charging, Wi-Fi,
  Bluetooth and the fast SD card mode (SDR104).
- At the end of Windows setup ("Just a moment", about 5 to 10 minutes): the
  emulators PPSSPP, Dolphin, DuckStation and ARMSX2, Moonlight for streaming
  games from a PC (Start menu), the Microsoft Visual
  C++ runtimes, the Vulkan loader, the Vita's power button and display
  settings, and the VitaControl panel (press HOME).
- A few minutes after the first sign-in, the Mali graphics driver installs
  and Windows restarts once by itself (a one-minute notice comes first). The
  screen can go blank for a moment before that restart.

VitaControl (HOME button)
- Quick settings, controller, display, performance, Graphics (per-game
  graphics options; Experimental options can make a game slower or draw
  wrongly, and "Reset this game" undoes them) and System. Press HOME twice
  for the on-screen keyboard; it also opens when you tap a text field.

If something did not install
- Logs: C:\VitaTools\Setup\FirstSetup.log and FirstLogon.log.
- Run C:\VitaTools\Setup\Run-FirstSetup.cmd as administrator to repeat the
  first-start setup, or C:\VitaTools\Enable-VitaMali.cmd for the graphics
  driver alone.

Power button: a short press turns the screen off and on. To shut down, use
Start > Power > Shut down.

DuckStation needs a PlayStation BIOS file and Dolphin and PPSSPP need games:
you supply those yourself.

ARMSX2 (PS2) is in C:\Games\ARMSX2 and keeps everything in that folder. Put
the BIOS from your own PS2 in its bios folder; the renderer is already set to
Vulkan and the controls to the Vita's own (input profile "RG Vita").

OneDrive is turned off: it is not removed from Windows, but it does not set
itself up or start at sign-in (policy "Prevent the usage of OneDrive for file
storage", HKLM\SOFTWARE\Policies\Microsoft\Windows\OneDrive
DisableFileSyncNGSC = 1). To use it, delete that value, then run
C:\Windows\SysWOW64\OneDriveSetup.exe.

Windows Update is held at Windows 11 23H2: version 24H2 and later do not
start on this processor. Monthly updates still install. Windows Update also
does not replace the Vita's drivers. The values are under
HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate.

The WINPE partition (the installer) has no drive letter in Windows, so it
does not show as a drive. Disk Management can give it one if needed.

Lighter Windows: at the first sign-in the image turns off background
services, scheduled tasks and suggestions that only cost the SD card, memory
or processor here: the file indexer, Superfetch, telemetry, maps,
location, printing (Print Spooler), fingerprint and face sign-in, the
scheduled defragmentation and Defender's scheduled scans (Defender itself
stays on), Widgets, Chat, Copilot, background apps and Start suggestions.
Windows Update, Wi-Fi, Bluetooth, sound, the Store and the Xbox services are
not touched. The list and what each one is are in
C:\VitaTools\Tune\VitaTune.ps1. To get everything back (for example to
print), run C:\VitaTools\Tune\Undo-VitaTune.cmd and restart;
Apply-VitaTune.cmd turns the trim on again.

Remote access: OpenSSH Server is installed but off. See
C:\VitaTools\RemoteAccess\README-SSH.txt.
