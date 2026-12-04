# Official source migration and macOS adaptation

## Current personal fork policy, 2026-11-10

The user explicitly switched to the personal fork and authorized replacement on reachable devices. Mac runs 3.2.0.1 build 75 with its existing identity. OMEN and ROG run the personal AlexbeatsZ.Sefirah package after verified LocalState migration; the old Store installations were removed. K70 runs the private-key-signed Android fork with root clipboard, a new identity and renewed pairings. The offline tablet remains on its prior installation. The historical official-signature instructions below describe the previous deployment policy. Current release and management reference: ../fork-management.md. Keep manual coordinated updates and preserve all current signing keys.

## Scope and baseline

Windows runs the upstream Microsoft Store-signed package (`shrimqy.Seki-PhoneLink`, Store ID 9PJV6D1JPG0H). Since 2026-10-16, Android (Redmi K70 and Xiaomi Pad 6 Pro) runs the upstream release APK with its official signature (certificate digest a1d6712b in dumpsys). To upgrade, `adb install -r` the release APK from shrimqy/Sefirah-Android directly; do not re-sign it.

Switching signatures required uninstalling the app, which also removed its identity. The pairing key lives in AndroidKeyStore, bound to the app UID and not exportable, so app data cannot be carried across a signature change. ANDROID_ID also changes with the signing key, so the device ID changes too (phone 27d30f950c731e8f→7ec941425ab33391, tablet 97402ee450a154a6→d4bcf93c37a07ae6). Desktops must delete the old entry through the app's Remove action, which also unregisters Windows sync roots, and then pair again. Desktop per-device settings are sparse JSON files in Devices/<id>/settings.json. Copy the old values into the new ID's file while Sefirah is stopped. After the uninstall, kill any leftover `sefirah_worker` (shell uid, started through Shizuku from the old APK path). Toggling Auto-detect clipboard makes the new app start its own worker. pm grant/appops restore most permissions; Shizuku authorization and the storage folder are confirmed in the app's onboarding.

The Store updates Windows by itself; when it moves to a new protocol version, every peer must follow. A 3.1.0 peer could not parse v3.2.0's ConversationsRequest. `GetMessagesFromBuffer` threw for that line, discarding the whole received batch, including an Authentication message in the same read. Mac build 70 skips only the bad line, but Windows and Android builds still drop the batch. Phone, tablet, Mac and Windows therefore need to be upgraded together.

macOS has no upstream release asset. The local arm64 build merges the official desktop release tag (currently v3.2.0, merged in 93848a1; previously `bfea958`). Its additions are the Uno macOS host, AppKit window/status-item/login lifecycle, notifications, battery, system volume, Finder storage volumes (build 73), external SFTP browsing and macOS power commands. Fork device groups, control API and Bluetooth handoff are outside this adaptation.

The dedicated `src/Sefirah.Desktop` project retains the executable name `Sefirah.Desktop`. Uno derives the application data location from this name. The bundle ID `com.castle.sefirah`, existing local signing identity and `~/Library/Application Support/Sefirah.Desktop/LocalState` remain stable. A new assembly name can silently create a different data directory and lose the visible pairing list.

The native `Contents/MacOS/Sefirah.Desktop` executable hosts the self-contained runtime through `hostfxr_main_startupinfo`, keeping the managed assembly and runtime in Resources. Do not replace this with `execv` into Resources: that makes `NSBundle.mainBundle` lose the application identity, so native Notification Center registration fails even though pairing and the window still work. Keep the host process, working directory, managed assembly name and launch arguments stable.

The shared managed entry point must resolve `DBusAddress.Session` and register
the D-Bus single-instance service only on Linux, with address discovery inside
the existing best-effort exception boundary. On macOS an inherited XQuartz
`DISPLAY`, with no `DBUS_SESSION_BUS_ADDRESS`, made Tmds.DBus.Protocol 0.94.2
probe X11 and load Linux's `libX11.so.6` before Uno initialized, aborting the
application. Mac build97 gates this path by platform; do not clear the user's
environment or install an X11 dependency to mask the startup bug. Verify normal
and `--login-startup` launches with that environment present. When adapting this
entry point to another project, review its native lifecycle and Linux activation
contract instead of copying this platform policy without checking them.

## Preserving identity

Before replacing a program, stop its process and preserve its database, PFX, device settings and general settings in the task staging directory. The selected official desktop schema is 5; the Android schema is 2. Do not copy a database across incompatible schema versions: upstream's unsupported-version fallback can recreate it.

Windows package identities differ, so copy the old LocalState to the new package's LocalState before activation. Start the MSIX through `shell:AppsFolder/<family>!App`; running `Sefirah.exe` directly lacks package identity and fails at `Package.Current`. Remote AppX deployment must run in the logged-in user's interactive scheduled task, not the SSH service context.

For Android, verify signing compatibility before `adb install -r -d`. The official version code is 35 while the old fork code was 52; `-d` is needed for this intentional downgrade. Do not uninstall or clear application data. Check that the original first-install timestamp remains and that trusted peers authenticate afterward. The release APK is not debuggable, so post-update `run-as` is unavailable.

Compare local IDs, schema, peer certificate bytes and the private PFX before/after. Do not compare a whole live database hash: address discovery and ordinary message delivery change it. A TCP connection alone does not prove trusted authentication. Use explicit `Paired device ... verified` logs or the Android connected UI with current battery/audio messages.

## Update policy

All peers must run the same Sefirah release, and the user upgrades them only manually and together. A 3.1.0 peer could not authenticate with a 3.2.0 peer: unknown message types made it discard whole receive batches, including Authentication. The only automatic updater was the Microsoft Store. On 2026-10-16, OMEN and ROG received `HKLM\SOFTWARE\Policies\Microsoft\WindowsStore` `AutoDownload=2` (DWORD). The Store has no per-app switch, so this stops automatic updates for every Store app on those machines. Remove the value to restore Store auto-updates. The in-app Windows UpdateService only notifies and downloads after a click. The macOS UpdateService is a no-op, and both Android devices run the officially signed APK, sideloaded with adb, with no installer package. Neither can change version unattended.

To upgrade, merge the upstream tag into the macOS branch and deploy the Mac build. Run `adb install -r` with the official upstream APK on the phone and tablet. Update the Windows Store packages manually. Only then check authentication across all peers.

## Legacy actions and missing Android icons

The fork stored polymorphic `$type: Process` actions with top-level `Path` and `Arguments`. Official 3.1.0 uses `ActionId`, `Icon` and a `Settings` object. Copying old JSON without conversion results in generic Apps icons and unusable command configuration.

`tools/migrate-legacy-actions.py` recognizes exact built-in Windows/Linux power commands and translates them to official Power actions. It preserves IDs, names and explicit confirmation preferences. Unknown process commands become Run actions with their existing arguments and execution settings. Unknown legacy types abort before writing. Existing official actions are unchanged. The converter backs up the original file and atomically replaces it, while Sefirah is stopped. Reconnect Android peers to receive the refreshed action list.

Verify with `uv run --no-project tools/test_migrate_legacy_actions.py`. Never test migration by actually invoking shutdown, restart, logoff or lock actions on a live device.

## Building and packaging macOS

Publish with the existing project SDK:

```powershell
dotnet publish src/Sefirah.Desktop/Sefirah.Desktop.csproj -c Release -r osx-arm64 --self-contained -p:PublishDir=C:/Users/Meta/Project/Workspaces/Sefirah/Sefirah/artifacts/osx-arm64/runtime/
```

The Uno macOS package is pinned to `6.8.0-dev.46`, matching the currently resolved Uno runtime. Copy the published `runtime` directory as `mac-runtime.tar.gz` and AppIcon into `/tmp/.agents/<task>/`. Assembly reads native source, plists and entitlements directly from the current repository to avoid stale staging copies. The Finder Share extension, native device picker and shared inbox lifecycle are described in `macos-sharing.md`. `tools/assemble-macos.sh <staging-dir> <existing-signing-identity>` compiles the bridges and assembles/signs the bundle. Compile native code with `-Wall -Wextra -Werror`; validate with `codesign --verify --deep --strict`.

The desktop project overrides SSH.NET to 2026.0.0 and its required BouncyCastle.Cryptography to 2.7.0. This removes the 2025.1.0 NU1903 restore warnings without changing the official Windows project's central package versions. The desktop adaptation does not use SCP. Build 73 bundles rclone for native Finder storage volumes, with an explicit external SFTP handler retained; see `macos-storage.md`. Run `tools/fetch-rclone-macos.sh <staging-dir>` before bundle assembly.

Windows tar archives do not retain the published Mach-O executable bit. Always `chmod +x` the runtime `Sefirah.Desktop` after the final archive extraction and before signing. Re-extracting a publish archive over a staged app removes that bit again; the native launcher then exits with `Permission denied` even though the signature verifies.

SSH code signing may fail with `errSecInternalComponent` because its session cannot access the login keychain identity. A temporary LaunchAgent in the existing GUI user's domain can sign with the same identity without changing keychain permissions. Remove temporary sign/debug agents and Windows migration tasks when finished; keep only the established login-startup agent.

## Screen mirroring tools

The bundle ships the official Genymobile scrcpy 5.0.1 macOS arm64 release in `Contents/Resources/scrcpy` (fetched and sha256-verified by `tools/fetch-scrcpy-macos.sh`, signed with the app identity by `assemble-macos.sh`). scrcpy locates `scrcpy-server`, `scrcpy.png` and `disconnected.png` beside its own executable. Version 5.0 adds VideoToolbox hardware decoding and has no command-line breaking changes relative to the arguments Sefirah builds.

When the scrcpy or adb setting is empty or points to a missing file, startup fills it from the bundle, then PATH, then Homebrew/MacPorts bin directories. A user-selected path that still exists is never replaced. Every scrcpy process (mirroring and `--list-encoders`) receives `ADB=<configured adb>` and a PATH that includes package-manager bin directories, because Finder/LaunchAgent processes inherit only the system PATH. The native picker resolves symlinks, so selections under `Cellar/` or `Caskroom/` are mapped back to `/opt/homebrew/bin/<tool>` to survive `brew upgrade`. The bundled and Homebrew adb share the default 5037 server; matching versions avoid server restarts.

This approach follows the bundling design in madeye/Sefirah-Mac (a separate SwiftUI rewrite) but keeps the whole release in one Resources directory instead of splitting Mach-O helpers into `Contents/MacOS`, because this bundle is locally signed rather than notarized.

## macOS limits

The upstream Linux media-session implementation remains a no-op on macOS. The adaptation exposes one system output for volume/mute. CoreAudio listeners follow the default output and its volume/mute properties; a 100 ms debounce reads the system state and sends Active updates to connected AudioSync peers. Registration changes and callbacks are serialized on the main queue, while AppleScript reads/actions are bounded to five seconds. Initial connection still sends New; duplicate state broadcasts are suppressed. The adaptation does not enumerate separate output devices. Build 73 mounts each advertised SFTP storage path into Finder through bundled rclone and the system WebDAV filesystem; build 72 and earlier only launch an external SFTP handler. See `macos-storage.md` for lifecycle and acceptance boundaries. Hibernate has no supported macOS equivalent and logs that limitation; no global power configuration is changed. Power commands may require the existing Automation/Accessibility grants and are not acceptance-tested by disrupting a logged-in session.

Notifications use UNUserNotificationCenter under the stable Sefirah bundle identity. Register the delegate at startup, including background startup, so notifications left from a previous process retain their action path. Permission is requested on the first display attempt, without blocking network initialization. Respect the user's system notification preference; do not change it automatically.

Remote notifications retain their device, key, tag and group in native userInfo. Empty tags fall back to the notification key. The adapter supports up to four native buttons, including text reply when available; replies and click indexes use the existing official messages. A default click opens Sefirah. Clipboard actions open only validated web URLs; completed-transfer clicks open an existing file/folder. Call notifications remain informational. Tag/group removal covers pending and delivered notifications; receiving Removed from a peer also removes the matching native entry after the official repository confirms deletion. Intermediate transfer progress stays in the app.

Acceptance on 2026-10-04: a probe on ROG authenticated with its existing PFX against the unchanged Mac certificate and received New plus live Active volume/mute messages. Local volume changes and remote mute actions were checked, then volume 56% and mute=true restored. The final host registered the native notification delegate, kept the data identity, started hidden, reopened its minimized window, and opened/cancelled the native file picker. System Settings showed Sefirah notifications disabled; banner/action/removal UI acceptance awaits permission for a temporary enable-and-restore test. Do not describe registration or request completion alone as notification delivery acceptance.

Shared transport follow-up: NetCoreServer 8.0.7 (package source commit `cb58a43ba0bbce6182d9a5259388c75763d63db7`) returns from its private SslSession.ProcessReceive callback when a connection is no longer handshaked or its stream ID changed, before EndRead can observe the operation result. Reconnect logs show matching unobserved canceled SslStream reads. This is a source-supported explanation, not a verified shared-library fix. No global exception suppression or transport replacement was added.

Desktop↔desktop links are asymmetric in the official core: a desktop server never replies with Authentication to a paired desktop, so the connecting desktop never marks it connected. Mac build 70 fixes this for every link with the Mac at one end; see `docs/design/desktop-link-auth.md`. Windows↔Windows links stay one-way.

Closing the window hides it while networking remains active. Status-item clicks and application reopen display the existing window. Login startup uses the established `SefirahLoginLauncher` and `--login-startup` argument.

The General settings page exposes login startup on macOS and Windows. macOS uses login/background wording, and changing the option immediately reconciles its existing per-user LaunchAgent. Linux mount backend settings are shown only on Linux; macOS uses its built-in WebDAV filesystem instead of these backends. Windows-only picker HWND initialization must stay behind `#if WINDOWS`, otherwise the exception is caught before the native macOS picker can open.

Maximized login startup on macOS explicitly sizes the native window to its screen's visible frame (excluding the menu bar and Dock). Merely activating/showing the Uno window leaves it at the default 1024x668 frame. Background startup must remain hidden, and ordinary user opens must still restore a minimized or closed-to-background window.
