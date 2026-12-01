# Windows sharing

Windows 3.2.0.20 adds a packaged native `IExplorerCommand` in the file context menu. The command is hosted by the system COM surrogate, so querying the menu never boots the managed application. The manifest registers the same CLSID in `windows.fileExplorerContextMenus` and `windows.comServer`. The native DLL is built from source with the installed Visual Studio MSVC toolchain and packaged with the app. No registry script, machine-wide registration or Explorer restart is required by the implementation.

General settings exposes **File context menu sharing**, default enabled. The persisted `WindowsShareContextMenuEnabled` setting is mirrored to `LocalState/WindowsShareMenu.disabled` for the native shell command. Disabled state makes `GetState` return `ECS_HIDDEN` and `Invoke` refuse a stale menu click. Initialization reconciles the marker from settings, and the settings setter updates it immediately. Disabling this command does not unregister the existing Windows system Share target. Both share entry points open only the independent device picker.

## Request handoff

The native command accepts 1–1000 filesystem files. Folders, virtual Shell objects and selections over the limit are hidden. Invocation creates a GUID-named UTF-16LE NUL-separated path list in the package's own `LocalState/ShareRequests`, writing a temporary file and renaming it before launching `sefirah://share/<guid>`. Paths never become shell command lines or URI parameters. A failed activation deletes its request; later invocations prune abandoned requests older than ten minutes. The managed receiver accepts only a GUID in this fixed inbox, enforces size/count/age limits and deletes the request even if a file cannot be resolved. Files are referenced in place, not copied to staging.

## Window lifecycle

The old Windows code explicitly showed `App.MainWindow` for ShareTarget activation and again before its main-window-owned ContentDialog. Both paths are replaced by `WindowsShareService`.

On cold share startup, classify the activation before the first `Activate`/`Show` branch. Initialize the tray, saved devices and network in the background. Once initialization completes, process the original share activation. Redirected activations await the same readiness task before accessing the main dispatcher. System ShareTarget and the native command both use a standalone WinUI `Window`, never a ContentDialog attached to the main window. Ordinary app launches and tray opens retain their normal main-window behavior. An already visible main window is left as it is.

Each request owns its picker and cancellation task. Requests serialize through a semaphore. The picker polls connected paired devices every 500 ms, so cold-start reconnections appear without reopening it. A selected device must still be connected at confirmation. Even one available device requires explicit selection/confirmation; no device means a visible explanation and Cancel. Closing or cancelling sends nothing and keeps the main window hidden. After confirming, close the picker and await the existing `IFileTransferService.Send` path; the background process and normal transfer notifications own the transfer. A system ShareOperation is completed only after this awaited workflow, with failures reported to the source.

## Build and acceptance

Use the existing Windows publish instructions in AGENTS.md. `BuildWindowsShareExtension` invokes `tools/build-windows-shell.ps1` before packaging; it locates Visual Studio with vswhere and compiles the DLL with `/W4 /WX /MT`. Keep Windows x64/ARM64 output architectures aligned with the package platform. The native DLL uses the current packaged COM identity to locate its own app state, not a hard-coded publisher hash or package version.

Acceptance must cover packaged COM activation, menu visibility enabled/disabled, Unicode/multi-file selection, no-device handling, warm and cold activation, cancellation, and actual transfer. Enumerate visible windows owned by the app to establish that no main window was shown; successful URI launch alone does not prove this. Keep both Windows installations' identities and paired-device records intact during upgrades.
