RG Vita Pro - Windows 11 Home (deployment image r4, December 2026)
==================================================================

What this image sets up by itself
- Drivers for the panel, touch, controls, audio, battery and charging, Wi-Fi,
  Bluetooth and the fast SD card mode (SDR104).
- At the end of Windows setup ("Just a moment", about 5 to 10 minutes): the
  emulators PPSSPP, Dolphin and DuckStation, Moonlight for streaming games
  from a PC (Start menu), the Microsoft Visual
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

FEX (experimental, off): another emulator for Intel/AMD programs, with AVX
and AVX2. See C:\VitaTools\FEX\README-FEX.txt.
