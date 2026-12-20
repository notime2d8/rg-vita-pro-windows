# Windows 11 on the Anbernic RG Vita Pro

Build a microSD card that installs Windows 11 on the Anbernic RG Vita Pro
(RK3576), with drivers for the controls, screen, graphics, sound, Wi-Fi,
Bluetooth, battery and USB-C, and a set of emulators ready to go.

![Windows 11 Home on the RG Vita Pro: Task Manager shows the Rockchip RK3576 CPU and the Mali GPU](docs/vita-desktop.png)

![VitaControl, the Vita's quick-settings panel (HOME or Menu + R1): brightness, volume, speaker and headphone boost, power mode, controller type](docs/vitacontrol.png)

This repository is the starting point. It holds the image builder and a
manifest for Android's `repo` tool that brings in the sources: the UEFI
firmware, the Windows drivers, the Mali graphics driver and the Wi-Fi
driver.

| Project | What it is |
| --- | --- |
| [edk2-rk3576](https://github.com/notime2d8/edk2-rk3576/tree/rg-vita-pro) | UEFI firmware: ACPI tables, battery and charger, USB-C power and DisplayPort, CPU speed scaling |
| [woa-rk3576](https://github.com/notime2d8/woa-rk3576/tree/rg-vita-pro) | Windows drivers and tools: SD, I2C, audio, gamepad, touch, battery, USB-C, Bluetooth, VitaControl |
| [wddm-mali-g52](https://github.com/notime2d8/wddm-mali-g52/tree/rg-vita-pro) | Mali-G52 display and graphics driver (panel, HDMI, DisplayPort; Vulkan, OpenGL and Direct3D through Mesa) |
| [rtw89-win](https://github.com/notime2d8/rtw89-win/tree/rg-vita-pro) | Realtek RTL8852BS Wi-Fi driver |
| this one | `build.sh`, the image builder, the deployment and first-start scripts |

The forks build on [gahingwoo](https://github.com/gahingwoo)'s
woa-rockchip, edk2-rk3576 and wddm-mali, and on Mesa's Panfrost and PanVK.
The Windows drivers are test-signed: the card turns on test signing, and
Windows shows "Test Mode" in a desktop corner.

## What you need

- An RG Vita Pro and a microSD card of 32 GB or more (A1/A2; a fast card
  makes a big difference, Windows runs from it).
- A Linux PC (Debian, Ubuntu or similar) with about 40 GB free.
- A Windows 11 **23H2** ARM64 ISO or ESD, for example
  **22631.7714 (23H2) Latest** from the
  [Windows on Arm Downloader](https://arkt-7.github.io/woawin/); see
  [iso/README.md](iso/README.md). 24H2 and later do not start on the
  RK3576.

## Build

```bash
sudo apt install repo python3 curl xz-utils p7zip-full wimtools mtools fdisk gdisk ntfs-3g dosfstools
mkdir rg-vita-pro && cd rg-vita-pro
repo init -u https://github.com/notime2d8/rg-vita-pro-windows -b main
repo sync -c
cp ~/Downloads/<your 23H2 ARM64 .iso or .esd> iso/
./build.sh
```

`build.sh` takes about 10 minutes and writes
`out/VitaPro-Windows11Home-22631-<date>.img` (28 GB) and its `.sha256`.
It downloads about 730 MB, each file checked against
[config/assets.conf](config/assets.conf):

- upstream woa-rk3576's WinPE 0.7.0, which runs the installation on the
  Vita;
- this project's release: the firmware and the driver, graphics and tool
  packages;
- Realtek's Wi-Fi and Bluetooth firmware, from linux-firmware and Armbian;
- the Visual C++ runtimes, the Vulkan loader and the apps.

Options (`./build.sh --help`):

| Option | |
| --- | --- |
| `--edition "Windows 11 Pro"` | another edition from the ISO (default Home) |
| `--list-editions` | list the editions in the ISO and stop |
| `--size 58G` | a bigger C: for a 64 GB card (default 28G fits 32 GB) |
| `--no-apps` | no emulators, VLC or Moonlight |
| `--from-source` | build the firmware from `edk2-rk3576` instead of downloading it |
| `--ssh-key key.pub` | developer images: OpenSSH Server for this key at first sign-in |
| `--wifi-profile file.xml` | your own images: a Wi-Fi network exported on Windows with `netsh wlan export profile name=NAME key=clear`, added at first sign-in. The image holds its password, so don't share it |

## Install

1. Write the image to the whole card (not a partition), with
   `sudo dd if=out/VitaPro-....img of=/dev/sdX bs=4M conv=fsync status=progress`,
   balenaEtcher or Rufus. The firmware is part of the image.
2. Put the card in the Vita's first card slot (the one it boots from),
   take any card out of the second slot, and switch it on.
3. WinPE starts and prepares Windows on the card: drivers, graphics, apps
   and settings, about 10 minutes, with each step on screen. The Vita then
   restarts.
4. Windows setup finishes on the Vita (about 10 minutes and a few
   restarts). Answer the questions with the touchscreen; a USB keyboard
   helps for typing.
5. At the end of setup ("Just a moment") the apps and runtimes install by
   themselves. A few minutes after the first sign-in the Mali graphics
   driver installs and the screen goes black for a moment.

Press HOME for VitaControl: controller mode, LEDs, display, sound, CPU and
GPU speed, graphics options. `C:\VitaTools\README.txt` on the Vita says
what the image set up and what is optional (SSH, VitaTune).

## What is on the card

| Part | Contents |
| --- | --- |
| 0 - 32 MiB | UEFI firmware (U-Boot SPL, TF-A, EDK2) and its settings |
| WINPE (520 MiB) | WinPE with the deployment script `deploy-vita-sd.cmd`; the drivers (`VitaHardware`), graphics (`VitaDisplay`) and tools (`VitaTools`) it stages |
| EFI (120 MiB) | empty; the deployment writes the Windows boot files |
| Windows | Windows applied from your ISO on the PC (wimlib), plus `VitaApps.wim`: the first-start scripts, VitaControl, runtimes and apps |

Apps: PPSSPP, Dolphin, DuckStation, ARMSX2 (PS2, Windows ARM64 build),
DSperate (DS), Azahar (3DS), VLC and Moonlight. The emulators come with settings for the
Vita's screen and controls. Twenty-four built-in Windows apps the Vita does
not need (ads, trials, phone, camera and similar; see
[RemoveApps.txt](image/VitaHardware/RemoveApps.txt)) are removed during
the installation.

## Where the release files come from

`build.sh` downloads the files in [config/assets.conf](config/assets.conf)
and checks each sha256. Most come from their own projects; these are on
this repository's [r13](https://github.com/notime2d8/rg-vita-pro-windows/releases/tag/r13)
(firmware and packages), [r12](https://github.com/notime2d8/rg-vita-pro-windows/releases/tag/r12)
(the Vulkan loader and the emulators), [r11](https://github.com/notime2d8/rg-vita-pro-windows/releases/tag/r11)
(the ARM64 Visual C++ runtime) and [r8](https://github.com/notime2d8/rg-vita-pro-windows/releases/tag/r8)
(Moonlight) releases:

| File | Source |
| --- | --- |
| `VitaPro-firmware.img.xz` | [edk2-rk3576](https://github.com/notime2d8/edk2-rk3576/tree/rg-vita-pro), the commit in `default.xml` (`--from-source` builds it) |
| `vita-packages.tar.xz` | Windows drivers from [woa-rk3576](https://github.com/notime2d8/woa-rk3576/tree/rg-vita-pro) (SD card driver dwcmshc 9.99.0.13) and [rtw89-win](https://github.com/notime2d8/rtw89-win/tree/rg-vita-pro) (rtw89win 0.0.11.13), the Mali graphics driver from [wddm-mali-g52](https://github.com/notime2d8/wddm-mali-g52/tree/rg-vita-pro) (Mali 7.11.47.2893), VitaControl 1.0.47 with DXVK 32-bit d3d9/d3d8 for older games, and VitaRotate; test-signed |
| `vulkan-1.dll` (ARM64X, x86) | the Khronos [Vulkan-Loader](https://github.com/KhronosGroup/Vulkan-Loader) vulkan-sdk-1.4.370.0 |
| `PPSSPP-v2.0.1-Windows-ARM64-vita.zip` | the official PPSSPP 2.0.1 Windows ARM64 zip with our own `PPSSPPWindowsARM64.exe`, built from the v2.0.1 source for ARMv8.0: depth rasterising stays on the emulator thread on big.LITTLE CPUs (as on phones), and the workarounds for ARM's own Mali driver are skipped on Mesa PanVK (they forced depth writes that slowed the Mali-G52) |
| `dolphin-master-2609-332-arm64-vita.7z` | our own Windows ARM64 build of Dolphin (upstream master at 932908c, built for ARMv8.0 with clang-cl), laid over the official development build 2609-332 folder. Vita changes: dual-core FIFO fixes, the CPU thread idles while a game polls the GPU token or waits in OSYieldThread, and texture memory is hashed once per frame and between texture invalidates (Metroid Prime +5.5%, Fire Emblem +11%). No `Updater.exe`, so Dolphin cannot replace itself |
| `ARMSX2-woa-11e9e4e.zip` | [ARMSX2](https://github.com/notime2d8/ARMSX2/tree/armsx2-woa-3.0.4), 3.0.4 + Windows on ARM cache flush, commit `11e9e4e` |
| `Moonlight-6.2.0-vita-arm64.zip` | [moonlight-qt](https://github.com/notime2d8/moonlight-qt/tree/rg-vita-pro), `vita/build.sh` |
| `dsperate-windows-arm64.zip` | [DSperate](https://github.com/notime2d8/DSperate/tree/rg-vita-pro), `tools/windows/build-arm64.sh` |
| `azahar-2127.1.1-arm64-vita.zip` | our own Windows ARM64 build of [Azahar](https://github.com/azahar-emu/azahar) 2127.1.1 (clang-cl, ARMv8.0, Qt 6.10.3; no binary patches). Vita changes: no geometry shaders on mobile GPUs (as on Android), the primitive topology baked into pipelines on PanVK (keeps the Mali vertex fast path; NSMB2 world map 64% to 89%), shader compile workers below normal priority, Vulkan + async shaders + accurate multiplication off + VSync off + audio stretching on as defaults on ARM64, and settings tabs that scroll so the Configure dialog fits the screen |
| `vc_redist.arm64.exe` | Microsoft Visual C++ 2015-2022 runtime 14.52.37025 for ARM64, unchanged (Azahar needs 14.52 or later) |

## This repository

| Path | |
| --- | --- |
| `build.sh` | the whole build |
| `default.xml` | the `repo` manifest, sources pinned to the release |
| `config/assets.conf` | every download, with its sha256 |
| `scripts/vita_image.py` | the image builder: Windows partition, deployment files, apps package, card |
| `image/` | what goes on the WINPE partition: `deploy-vita-sd.cmd`, hardware staging, `unattend.xml`, VitaTools |
| `image/winpe/startnet.cmd` | WinPE's start-up script: finds the card and runs the deployment |
| `apps/payload/` | first-start setup (`Vita-FirstSetup.ps1`), defaults, app installers and settings |
| `tools/vitarotate/` | VitaRotate, which turns WinPE's screen to landscape and imports the test certificates |

## Licences

The scripts in this repository are under the BSD-2-Clause-Patent licence
([LICENSE](LICENSE)), except `image/VitaTools/Tune`, which is adapted from
windows-switch and is GPL-2.0. The downloaded parts keep their own
licences: the drivers and firmware are BSD-2-Clause-Patent, GPL-2.0 or MIT
as their projects state; Realtek's firmware is under the rtlwifi firmware
licence; the apps under their own (DuckStation is CC BY-NC-ND 4.0).
