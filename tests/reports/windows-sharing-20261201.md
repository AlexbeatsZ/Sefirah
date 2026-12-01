# Windows sharing acceptance — 2026-12-01

## Delivered behavior

Windows 3.2.0.20 adds **通过 Sefirah 分享 / Share with Sefirah** to the packaged file context menu. General > **文件右键分享** defaults on and hides/restores the native command immediately. The existing Windows system Share target remains registered. Both entry points use the independent device picker; starting a share while the main window is hidden never calls its Show/Activate path. A running background process still handles connections and file transfers. If the main window was already visible, sharing leaves it visible.

## Build and package

- OMEN: Visual Studio 2026 MSVC native DLL, `/W4 /WX /MT`, successful compile.
- Release net10.0-windows10.0.26100 win-x64 self-contained MSIX publish passed. Packaging validates manifest schema and embedded version 3.2.0.20 and includes SefirahShellExtension.dll.
- Authenticode Valid, signer CN=AlexbeatsZ.Sefirah using the existing private signer on OMEN.
- Native Windows production transport regression: 185 checks passed, including 24 concurrent mutually authenticated TLS connections and real zero-byte/bulk handlers.
- Existing build warnings (nullable, trimming analysis, SSH.NET advisory and resource defaults) remain; no new dependency/runtime upgrade was made.

## Installed acceptance

OMEN and ROG upgraded in place to 3.2.0.20 via one-shot interactive scheduled tasks. Both install receipts assert retained local PFX bytes and device IDs; all five saved paired-device IDs and public pins remained in each host's status. Native COM activation succeeds from the interactive session. Opening/querying the native command does not launch the main .NET app.

- Registered IExplorerCommand `GetState`: enabled file selection = ECS_ENABLED (0); disabled marker = ECS_HIDDEN (2); filesystem directory = ECS_HIDDEN (2); ZIP archive file = ECS_ENABLED (0). Verified final 3.2.0.20; ZIP test caught and fixed the Shell SFGAO_FOLDER/SFGAO_STREAM distinction in the prior internal build.
- OMEN: settings UI shows the localized description and switch. UI Automation TogglePattern off/on creates/removes the marker and changes the actual registered command state accordingly.
- Warm menu invocation: main window hidden, two-file selection including `share-中文.txt`; only visible app window is `Sefirah · 选择一个设备`. Device list includes connected Android and desktop peers; Start disabled before selection.
- Cold menu invocation on both hosts: stop Sefirah, invoke registered COM command, enumerate top-level visible HWNDs by app PID. Only the independent picker appears. Cancel closes it, leaves the main window hidden and ShareRequests empty. Background app remains running and reconnects.
- OMEN actual system ShareTarget: native C++/WinRT source uses DataTransferManager with StorageItems; select Sefirah in system Share UI. Cold activation on the initial build and final-build activation open only the independent picker. The separate test-source window is excluded from app visibility assertions.
- Actual menu send from OMEN to K70: two files, including the Chinese filename, selected via UI Automation in the picker. Picker closes without a main window. Android `/sdcard/Download/sefirah/share-中文.txt` and `share-second.txt` contain the expected respective text. This menu transfer was on internal 3.2.0.19; the final 3.2.0.20 also completed a real system ShareTarget send to K70 (received duplicate-named file content verified), with the picker closing and the main window remaining hidden.

## Scope and evidence

No pairing, certificate, proxy or device-control setting was changed. Native menu registration was exercised through the same packaged COM activation used by Explorer; an extra physical Explorer right-click click-through was not automated. No separate all-peers-offline, ARM64, reboot/login or sleep acceptance was performed. Ordinary files are supported; directories and virtual Shell items are hidden. Each share still requires the background process, even though its main page stays hidden.

Reproducible test sources: `tests/windows-sharing/ShareProbe.cs`, `test-sharing.ps1`, `share-source.cpp`. Scripts run UI tests via one-shot interactive scheduled tasks and remove the task registrations. Evidence stays per host under `%LOCALAPPDATA%/Temp/.agents/sefirah-windows-sharing/` (install-receipt.json, final-cold-share.json, final-cancel.json, test-*.json, publish.log). Mac evidence copies in `/tmp/.agents/sefirah-windows-sharing/`. Temporary test host/build artifacts and superseded 3.2.0.19 installers are removed after final validation.
