# Put the Windows image here

Exactly one of:

- a Windows 11 **23H2** (build 22631) **ARM64** ISO, any language, or
- a 23H2 ARM64 `.esd` or `.wim` (an ISO's `sources/install.esd` or
  `install.wim`, or a download from the site below).

The RK3576 is an ARMv8.0 chip; Windows 11 24H2 and later need ARMv8.1
instructions and do not start on it. `build.sh` checks the build number.

The easiest source is the
[Windows on Arm Downloader](https://arkt-7.github.io/woawin/): pick
**22631.7714 (23H2) Latest** and your language, download the `.esd`, check
its SHA-256 against the one the page shows, and put it here. Microsoft also
offers 23H2 ARM64 media through Windows Insider and volume licensing, and
UUP dump can build an ISO from Microsoft's update servers.

You need a Windows licence for the device.
