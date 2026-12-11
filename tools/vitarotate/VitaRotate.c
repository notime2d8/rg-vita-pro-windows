// SPDX-License-Identifier: BSD-2-Clause-Patent
//
// Native ARM64 WinPE helper. The PE image has Win32 but no .NET runtime.
// The declarations below are the subset of the Windows ABI used here.

typedef __WCHAR_TYPE__ WCHAR;
typedef signed int LONG;
typedef unsigned int DWORD;
typedef unsigned short WORD;
typedef int BOOL;
typedef void *HANDLE;
#define IMPORT __declspec(dllimport)
#define NULL ((void *)0)

typedef struct {
    WCHAR DeviceName[32];
    WORD SpecVersion, DriverVersion, Size, DriverExtra;
    DWORD Fields;
    LONG X, Y;
    DWORD Orientation, FixedOutput;
    short Color, Duplex, YResolution, TTOption, Collate;
    WCHAR FormName[32];
    WORD LogPixels;
    DWORD BitsPerPel, Width, Height, Flags, Frequency;
    DWORD IcmMethod, IcmIntent, MediaType, DitherType;
    DWORD Reserved1, Reserved2, PanningWidth, PanningHeight;
} DISPLAY_MODE;

typedef struct {
    DWORD LowPart;
    LONG HighPart;
} ADAPTER_ID;

typedef struct {
    ADAPTER_ID Adapter;
    DWORD Id, ModeIndex, StatusFlags;
} DISPLAY_SOURCE;

typedef struct {
    ADAPTER_ID Adapter;
    DWORD Id, ModeIndex, OutputTechnology, Rotation, Scaling;
    DWORD RefreshNumerator, RefreshDenominator, ScanLineOrdering;
    BOOL Available;
    DWORD StatusFlags;
} DISPLAY_TARGET;

typedef struct {
    DISPLAY_SOURCE Source;
    DISPLAY_TARGET Target;
    DWORD Flags;
} DISPLAY_PATH;

// QueryDisplayConfig fills this opaque array. Only the paths are needed.
typedef struct {
    unsigned long long Storage[8];
} DISPLAY_PATH_MODE;

typedef struct {
    DWORD Type, Size;
    ADAPTER_ID Adapter;
    DWORD Id;
    WCHAR Name[32];
} DISPLAY_SOURCE_NAME;

typedef struct {
    DWORD Size;
    WCHAR *Reserved, *Desktop, *Title;
    DWORD X, Y, XSize, YSize, XCountChars, YCountChars, FillAttribute, Flags;
    WORD ShowWindow, ReservedBytes;
    unsigned char *ReservedData;
    HANDLE StdInput, StdOutput, StdError;
} STARTUP_INFO;

typedef struct {
    HANDLE Process, Thread;
    DWORD ProcessId, ThreadId;
} PROCESS_INFO;

_Static_assert(sizeof(DISPLAY_MODE) == 220, "DEVMODEW ABI");
_Static_assert(sizeof(DISPLAY_PATH) == 72, "DISPLAYCONFIG_PATH_INFO ABI");
_Static_assert(__builtin_offsetof(DISPLAY_PATH, Target.Available) == 60, "targetAvailable");
_Static_assert(sizeof(DISPLAY_PATH_MODE) == 64, "DISPLAYCONFIG_MODE_INFO ABI");
_Static_assert(sizeof(DISPLAY_SOURCE_NAME) == 84, "DISPLAYCONFIG_SOURCE_DEVICE_NAME ABI");
_Static_assert(__builtin_offsetof(DISPLAY_MODE, Orientation) == 84, "dmDisplayOrientation");
_Static_assert(__builtin_offsetof(DISPLAY_MODE, Width) == 172, "dmPelsWidth");
_Static_assert(sizeof(STARTUP_INFO) == 104, "STARTUPINFOW ABI");
_Static_assert(sizeof(PROCESS_INFO) == 24, "PROCESS_INFORMATION ABI");

IMPORT BOOL EnumDisplaySettingsW(const WCHAR *, DWORD, DISPLAY_MODE *);
IMPORT LONG ChangeDisplaySettingsExW(const WCHAR *, DISPLAY_MODE *, HANDLE, DWORD, void *);
IMPORT LONG GetDisplayConfigBufferSizes(DWORD, DWORD *, DWORD *);
IMPORT LONG QueryDisplayConfig(DWORD, DWORD *, DISPLAY_PATH *, DWORD *, DISPLAY_PATH_MODE *, void *);
IMPORT LONG DisplayConfigGetDeviceInfo(DISPLAY_SOURCE_NAME *);
IMPORT HANDLE GetProcessHeap(void);
IMPORT void *HeapAlloc(HANDLE, DWORD, __SIZE_TYPE__);
IMPORT BOOL HeapFree(HANDLE, DWORD, void *);
IMPORT DWORD GetModuleFileNameW(HANDLE, WCHAR *, DWORD);
IMPORT DWORD GetWindowsDirectoryW(WCHAR *, DWORD);
IMPORT const WCHAR *GetCommandLineW(void);
IMPORT HANDLE CreateFileW(const WCHAR *, DWORD, DWORD, void *, DWORD, DWORD, HANDLE);
IMPORT BOOL ReadFile(HANDLE, void *, DWORD, DWORD *, void *);
IMPORT HANDLE CertOpenStore(const char *, DWORD, HANDLE, DWORD, const void *);
IMPORT BOOL CertAddEncodedCertificateToStore(HANDLE, DWORD, const unsigned char *,
                                              DWORD, DWORD, const void **);
IMPORT BOOL CertCloseStore(HANDLE, DWORD);
IMPORT DWORD WTSGetActiveConsoleSessionId(void);
IMPORT BOOL WTSQueryUserToken(DWORD, HANDLE *);
IMPORT BOOL CreateProcessAsUserW(HANDLE, const WCHAR *, WCHAR *, void *, void *,
                                 BOOL, DWORD, void *, const WCHAR *, STARTUP_INFO *, PROCESS_INFO *);
IMPORT DWORD WaitForSingleObject(HANDLE, DWORD);
IMPORT BOOL GetExitCodeProcess(HANDLE, DWORD *);
IMPORT BOOL CloseHandle(HANDLE);
IMPORT void Sleep(DWORD);
IMPORT __declspec(noreturn) void ExitProcess(DWORD);

void *memset(void *Buffer, int Value, __SIZE_TYPE__ Count)
{
    volatile unsigned char *bytes = Buffer;
    while (Count != 0) {
        *bytes++ = (unsigned char)Value;
        --Count;
    }
    return Buffer;
}

enum {
    PanelLandscape = 1, // DMDO_90 is upright on the Vita Pro panel.
    DisplayOrientation = 0x00000080,
    WidthField = 0x00080000,
    HeightField = 0x00100000,
    UpdateRegistry = 1,
    TestMode = 2,
    RotationSuccess = 0,
    DisplayUnavailable = 1,
    DifferentDisplay = 2,
    ModeRejected = 3,
    CertificateFailed = 4,
    ExternalDisplayPresent = 5,
    QueryAllPaths = 1, // QDC_ALL_PATHS includes connected but inactive targets.
    PathActive = 1,
    GetSourceName = 1,
    OutputLvds = 6,
    OutputEmbeddedDisplayPort = 11,
    OutputEmbeddedUdi = 13
};

#define OUTPUT_INTERNAL 0x80000000u

static BOOL IsInternalOutput(DWORD technology)
{
    return technology == OUTPUT_INTERNAL || technology == OutputLvds ||
           technology == OutputEmbeddedDisplayPort || technology == OutputEmbeddedUdi;
}

static DWORD FindInternalDisplay(DISPLAY_SOURCE_NAME *device)
{
    DWORD pathCount, modeCount;
    if (GetDisplayConfigBufferSizes(QueryAllPaths, &pathCount, &modeCount) != 0 ||
        pathCount == 0 || modeCount == 0) {
        return DisplayUnavailable;
    }

    HANDLE heap = GetProcessHeap();
    DISPLAY_PATH *paths = HeapAlloc(heap, 0, pathCount * sizeof(*paths));
    DISPLAY_PATH_MODE *modes = HeapAlloc(heap, 0, modeCount * sizeof(*modes));
    DWORD result = DisplayUnavailable;
    if (paths && modes &&
        QueryDisplayConfig(QueryAllPaths, &pathCount, paths, &modeCount, modes, NULL) == 0) {
        const DISPLAY_SOURCE *internal = NULL;
        for (DWORD index = 0; index < pathCount; ++index) {
            const DISPLAY_PATH *path = &paths[index];
            BOOL active = (path->Flags & PathActive) != 0;
            if (!IsInternalOutput(path->Target.OutputTechnology)) {
                // An available or active external/unknown target may be HDMI.
                if (path->Target.Available || active) {
                    result = ExternalDisplayPresent;
                    break;
                }
            } else if (active && path->Target.Available) {
                internal = &path->Source;
            }
        }
        if (result != ExternalDisplayPresent && internal) {
            device->Type = GetSourceName;
            device->Size = sizeof(*device);
            device->Adapter = internal->Adapter;
            device->Id = internal->Id;
            if (DisplayConfigGetDeviceInfo(device) == 0 && device->Name[0] != 0) {
                result = RotationSuccess;
            }
        }
    }
    if (modes) {
        HeapFree(heap, 0, modes);
    }
    if (paths) {
        HeapFree(heap, 0, paths);
    }
    return result;
}

static DWORD RotateDisplay(void)
{
    DISPLAY_SOURCE_NAME device = {0};
    DWORD result = FindInternalDisplay(&device);
    if (result != RotationSuccess) {
        return result;
    }

    DISPLAY_MODE mode = {0};
    mode.Size = sizeof(mode);
    if (!EnumDisplaySettingsW(device.Name, (DWORD)-1, &mode)) {
        return DisplayUnavailable;
    }

    // Only operate on the Vita Pro panel's native mode and its transpose.
    if ((mode.Width != 1080 || mode.Height != 1920) &&
        (mode.Width != 1920 || mode.Height != 1080)) {
        return DifferentDisplay;
    }
    if (mode.Orientation == PanelLandscape) {
        return RotationSuccess;
    }

    if ((mode.Orientation & 1u) != (PanelLandscape & 1u)) {
        DWORD width = mode.Width;
        mode.Width = mode.Height;
        mode.Height = width;
    }
    mode.Orientation = PanelLandscape;
    mode.Fields = DisplayOrientation | WidthField | HeightField;
    if (ChangeDisplaySettingsExW(device.Name, &mode, NULL, TestMode, NULL) != 0) {
        return ModeRejected;
    }
    // A monitor can connect while Windows is checking the proposed mode.
    DISPLAY_SOURCE_NAME current = {0};
    result = FindInternalDisplay(&current);
    if (result != RotationSuccess) {
        return result;
    }
    if (current.Id != device.Id || current.Adapter.LowPart != device.Adapter.LowPart ||
        current.Adapter.HighPart != device.Adapter.HighPart) {
        return DifferentDisplay;
    }
    // WinPE may be able to apply the mode only for this session.
    if (ChangeDisplaySettingsExW(current.Name, &mode, NULL, UpdateRegistry, NULL) != 0 &&
        ChangeDisplaySettingsExW(current.Name, &mode, NULL, 0, NULL) != 0) {
        return ModeRejected;
    }
    return RotationSuccess;
}

static BOOL RunInConsoleSession(DWORD Session, const WCHAR *Executable)
{
    WCHAR command[] = L"VitaRotate.exe /once";
    WCHAR desktop[] = L"winsta0\\default";
    STARTUP_INFO startup = {0};
    PROCESS_INFO process = {0};
    HANDLE token;
    DWORD result = DisplayUnavailable;

    if (!WTSQueryUserToken(Session, &token)) {
        return 0;
    }
    startup.Size = sizeof(startup);
    startup.Desktop = desktop;
    BOOL created = CreateProcessAsUserW(token, Executable, command, NULL, NULL,
                                        0, 0x08000000, NULL, NULL, &startup, &process);
    CloseHandle(token);
    if (!created) {
        return 0;
    }

    CloseHandle(process.Thread);
    if (WaitForSingleObject(process.Process, 5000) == 0) {
        (void)GetExitCodeProcess(process.Process, &result);
    }
    CloseHandle(process.Process);
    return result == RotationSuccess;
}

static DWORD WatchSetup(void)
{
    WCHAR executable[512];
    DWORD length = GetModuleFileNameW(NULL, executable, 512);
    if (length == 0 || length >= 512) {
        return DisplayUnavailable;
    }

    // Setup can create a new interactive session after the machine task
    // starts. Rotate once per observed session and retry while it starts.
    DWORD rotatedSession = (DWORD)-1;
    for (DWORD poll = 0; poll < 240; ++poll) {
        DWORD session = WTSGetActiveConsoleSessionId();
        if (session != (DWORD)-1 && session != rotatedSession &&
            RunInConsoleSession(session, executable)) {
            rotatedSession = session;
        }
        Sleep(5000);
    }
    return rotatedSession == (DWORD)-1 ? DisplayUnavailable : RotationSuccess;
}

static DWORD TrustWinpeDisplaySigner(void)
{
    static const WCHAR certificate[] = L"mali-display.cer";
    WCHAR windows[32];
    WCHAR path[512];
    unsigned char bytes[2048];
    DWORD size = 0;
    DWORD length = GetWindowsDirectoryW(windows, 32);

    // This installer runs WinPE from X:. Trust the signer in WinPE's
    // temporary store only.
    if (length < 3 || length >= 32 ||
        (windows[0] != L'X' && windows[0] != L'x') ||
        windows[1] != L':' || windows[2] != L'\\') {
        return CertificateFailed;
    }
    length = GetModuleFileNameW(NULL, path, 512);
    if (length == 0 || length >= 512) {
        return CertificateFailed;
    }
    while (length != 0 && path[length - 1] != L'\\') {
        --length;
    }
    if (length == 0 || length + sizeof(certificate) / sizeof(certificate[0]) > 512) {
        return CertificateFailed;
    }
    for (DWORD i = 0; i < sizeof(certificate) / sizeof(certificate[0]); ++i) {
        path[length + i] = certificate[i];
    }

    HANDLE file = CreateFileW(path, 0x80000000, 1, NULL, 3, 0x80, NULL);
    if (file == (HANDLE)-1) {
        return CertificateFailed;
    }
    BOOL read = ReadFile(file, bytes, sizeof(bytes), &size, NULL);
    CloseHandle(file);
    if (!read || size == 0 || size == sizeof(bytes)) {
        return CertificateFailed;
    }

    const WCHAR *stores[] = {L"Root", L"TrustedPublisher"};
    for (DWORD i = 0; i < sizeof(stores) / sizeof(stores[0]); ++i) {
        // CERT_STORE_PROV_SYSTEM_W and CERT_SYSTEM_STORE_LOCAL_MACHINE.
        HANDLE store = CertOpenStore((const char *)10, 0, NULL, 0x00020000, stores[i]);
        if (store == NULL) {
            return CertificateFailed;
        }
        // X509_ASN_ENCODING and CERT_STORE_ADD_USE_EXISTING.
        BOOL added = CertAddEncodedCertificateToStore(store, 1, bytes, size, 2, NULL);
        CertCloseStore(store, 0);
        if (!added) {
            return CertificateFailed;
        }
    }
    return RotationSuccess;
}

static BOOL HasOption(const WCHAR *Command, const WCHAR *Option, int Length)
{
    const WCHAR *end = Command;
    while (*end != 0) {
        ++end;
    }
    if (end - Command < Length) {
        return 0;
    }
    end -= Length;
    for (int i = 0; i < Length; ++i) {
        if (end[i] != Option[i]) {
            return 0;
        }
    }
    return 1;
}

void VitaEntry(void)
{
    const WCHAR *command = GetCommandLineW();
    if (HasOption(command, L" /watch", 7)) {
        ExitProcess(WatchSetup());
    }
    if (HasOption(command, L" /trust-pe", 10)) {
        ExitProcess(TrustWinpeDisplaySigner());
    }
    DWORD result = DisplayUnavailable;
    for (int attempt = 0; attempt < 5; ++attempt) {
        result = RotateDisplay();
        if (result == RotationSuccess || result == ExternalDisplayPresent) {
            break;
        }
        Sleep(500);
    }
    ExitProcess(result);
}
