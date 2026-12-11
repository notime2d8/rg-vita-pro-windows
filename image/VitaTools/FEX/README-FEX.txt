FEX on the RG Vita Pro (experimental, off by default)
=====================================================

FEX is another emulator for Intel/AMD programs. Unlike the one built into
this Windows version it offers AVX and AVX2, which a few games require.

Turn it on:  right-click Enable-VitaFex.cmd, Run as administrator.
Turn it off: right-click Disable-VitaFex.cmd, Run as administrator.

A small x64 test program using AVX2 runs and exits normally on it
(December 10, 2026); games are untested. If x64 programs stop
opening after you turn it on, turn it off again; nothing else is changed.
"Enable-VitaFex.cmd trace" writes how far each program's start-up got to
the logs folder here. FEX keeps its own settings and logs in
%LOCALAPPDATA%.

Built from FEX-2612 (https://github.com/FEX-Emu/FEX, MIT license) with two
changes: reading system call numbers on Windows 11 23H2, and the start-up
trace.
