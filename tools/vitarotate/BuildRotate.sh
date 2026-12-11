#!/usr/bin/env bash
# SPDX-License-Identifier: BSD-2-Clause-Patent
set -euo pipefail
src="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
dest="${1:?usage: BuildRotate.sh /path/to/VitaRotate.exe}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

clang_bin="${CLANG:-clang-22}"
dlltool="${LLVM_DLLTOOL:-llvm-dlltool-22}"
linker="${LLD_LINK:-lld-link-22}"

import_library() {
    local dll="$1"
    shift
    {
        printf 'LIBRARY %s.dll\nEXPORTS\n' "$dll"
        printf '%s\n' "$@"
    } > "$work/$dll.def"
    "$dlltool" -m arm64 -d "$work/$dll.def" -l "$work/$dll.lib"
}

import_library kernel32 GetModuleFileNameW GetCommandLineW GetWindowsDirectoryW CreateFileW ReadFile WTSGetActiveConsoleSessionId WaitForSingleObject GetExitCodeProcess CloseHandle Sleep ExitProcess GetProcessHeap HeapAlloc HeapFree
import_library user32 EnumDisplaySettingsW ChangeDisplaySettingsExW GetDisplayConfigBufferSizes QueryDisplayConfig DisplayConfigGetDeviceInfo
import_library advapi32 CreateProcessAsUserW
import_library wtsapi32 WTSQueryUserToken
import_library crypt32 CertOpenStore CertAddEncodedCertificateToStore CertCloseStore

"$clang_bin" --target=aarch64-pc-windows-msvc -Oz -ffreestanding -fno-stack-protector \
    -Wall -Wextra -Werror -c "$src/VitaRotate.c" -o "$work/VitaRotate.obj"
"$linker" /machine:arm64 /subsystem:windows /entry:VitaEntry /nodefaultlib \
    "/out:$dest" "$work/VitaRotate.obj" "$work"/*.lib
