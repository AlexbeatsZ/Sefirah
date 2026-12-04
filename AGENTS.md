# Sefirah personal fork

## Goal
Maintain the user's personal fork with shared Windows/macOS transport and Android interoperability. Origin AlexbeatsZ/Sefirah, branch codex/personal-fork. Preserve installed identities and pairing data.

## Current State
- 2026-12-03 Mac 3.2.0.21/build97 fixes startup aborts when XQuartz sets DISPLAY: Program.Main resolves/registers D-Bus only on Linux, with address resolution inside its exception boundary. Installed with the existing certificate/identifiers; normal window and hidden --login-startup launches pass, private PFX/local ID/five paired certs/settings retained. See docs/design/official-migration.md; Windows/Android versions are unchanged.
- 2026-12-03 desktop 3.2.0.21 (branch fix/mdns-instance-rename) installed on OMEN/ROG (MSIX) and Mac build96 (managed swap + fixed-cert re-sign); identities retained. mDNS instance names can be renamed `id (2)` after a conflict: all advertisements carry TXT `deviceId`, readers use it (fallback strips ` (N)`). Unknown-ID dials that authenticate as a paired peer are adopted only if that peer has no live link, else closed. See docs/device-protocol.md Discovery.
- 2026-12-01 Windows 3.2.0.20 installed on OMEN/ROG: native file right-click share (General setting, default on), independent picker for both menu/system ShareTarget and hidden cold activation. Native COM, settings toggle, Unicode multi-file send and cold cancellation passed; identities/paired records retained. Read docs/design/windows-sharing.md and tests/reports/windows-sharing-20261201.md.
- 2026-12-01 Mac 3.2.0.18/build94 installed with a sandboxed Finder Share extension and standalone native device picker. Cold sharing initializes the app hidden; ready/launch handoff uses group.com.castle.sefirah. Real system sharing to K70 and cold-start cancellation/cleanup passed. Windows/Android stay at the versions below. Report: tests/reports/macos-sharing-20261201.md.
- 2026-11-26 desktop 3.2.0.18 / Mac build92 installed on Mac, OMEN and ROG; Android 3.2.0.10/code48 installed on K70, Pad 6 Pro and Pad 4 Plus. Both releases are published with signed assets. All six retain their local keys/IDs; final API check is 30/30 directed connections with matching current SPKI pins.
- Windows/macOS control and independent transfer TLS pin SHA-256 of DER SPKI. Existing saved certificates derive their pins without a database migration. API v2 adds local unpair/remove, explicit configuration-preserving rebind, public local certificate and peer fingerprints. Read docs/design/device-identity.md before editing identity/recovery.
- K70/OMEN/ROG were explicitly rebound from Pad 6 Pro's old public key to its verified current one. Pad 4 Plus's five missing local pairings were restored; other hosts kept their records/settings. This rollout preserved PFX bytes and Android first-install times/public keys. Report: tests/reports/device-identity-deployment-20261126.md.
- Mac and native Windows each pass 185 transport checks. Mac and Android real API synthetic-peer suites each pass 9 checks, including certificate renewal, old-key revocation and live unpair. Mac fixed signing certificate/identifier and Windows CN=AlexbeatsZ.Sefirah remain unchanged.
- Earlier port-reservation, ordered transport, manual disconnect/resume, one-shot controls and wireless ADB fixes remain included. Windows installs use a one-shot Interactive task with the actual WindowsIdentity user, not $env:USERDOMAIN; AppxBundle=Never produces an MSIX.

## Active Work
- 2026-12-01 K70→Mac clipboard outage: Android helper absent/Unavailable despite authenticated peers and retained APatch grant/options. Toggling rootClipboard restored Ready with the same host PID/connections; user's copy reached Mac at 15:19:16 PST. Initial launch failure is not captured. Android 3.2.0.12/code50 installed on K70; 40 host tests and two automatic helper restarts pass with the same host/four connections. Pre-release v3.2.0.12 published; post-upgrade actual copy pending; see tests/reports/clipboard-recovery-20261201.md and Android docs/design/clipboard-recovery.md.
- Mac build95 adds General > Sefirah file connection. Persistent default true; disabling cancels startup/unmounts only Sefirah volumes and blocks remount/browse; independent Finder favorites and pairing/clipboard/notifications/file sending remain available. Read docs/design/macos-storage.md. Native mount suite and installed UI acceptance passed; switch is off on Mac, Sefirah file workers/mounts=0 while independent WebDAV stays available.
- Verify the one-shot ringer changes on physical devices after upgrading the affected peers.
- Login/sleep recovery, locked/background continuity and physical UI acceptance remain pending; all six device upgrades and current pairing recovery are complete.
- Broader schema generation, unified management CLI, UI-dispatch injection and full PairedDevice separation remain future architecture work.

## Build / Run / Test
- Read docs/device-protocol.md and docs/design/desktop-link-auth.md before changing transport/authentication.
- dotnet run --project tests/Sefirah.Adb.Regression -c Release
- dotnet run --project tests/Sefirah.Transport.Regression -c Release
- dotnet run --project tests/Sefirah.MacShare.Regression -c Release
- Publish src/Sefirah/Sefirah.csproj Release net10.0-windows10.0.26100 win-x64 with Platform=x64, SelfContained=true, WindowsAppSDKSelfContained=true, TargetFrameworks restricted to Windows, GenerateAppxPackageOnBuild=true. Use existing .private signer and verify Get-AuthenticodeSignature.
- When bumping a desktop release, update both src/Directory.Build.props and src/Sefirah/Package.appxmanifest; verify the embedded MSIX manifest version before installation. Windows AppxBundle=Never, signing disabled at publish, then signtool with existing .private signer.

## Durable Lessons
- On macOS, Tmds.DBus.Protocol 0.94.2 DBusAddress.Session can fall back to X11 when DISPLAY is inherited from XQuartz and DBUS_SESSION_BUS_ADDRESS is absent. Resolve it only for Linux, inside the startup catch; an earlier normal launch without that environment does not cover login startup.
- Never use an mDNS instance label as identity. A renamed phone instance made desktops dial it as unknown every second; the phone accepted each dial and replaced its live link while Windows ignored it (phone "connected", Windows "disconnected", clipboard lost). Check `dns-sd -B _sefirah._udp` for `(2)` and the Windows log for bare `Connecting to <ip>` storms without `Connecting to paired device`.
- Sandboxed NSWorkspace launches ignored arguments and did not deliver the tested environment marker. Share cold startup uses a fresh, consumed App Group marker before UI construction; do not replace it with argument-only activation. Read docs/design/macos-sharing.md before changing that lifecycle.
- Schannel regression certificates need PFX-imported private keys; CreateSelfSigned's ephemeral CNG key failed before certificate validation.
- Observable PairedDevice properties need the UI dispatcher on Windows.
- macOS allows several listeners in one process to bind the same TCP port and only one receives connections; never rely on bind failure alone to pick a free transfer port.
- Preserve per-transport TLS binding, ordered dispatch, TCP backpressure and single-owner close. Run transport regressions on Windows and macOS after runtime/library upgrades.

## Docs Index
- docs/design/windows-sharing.md covers native Explorer menu registration, the settings marker, share handoff and picker-only activation.
- docs/design/macos-sharing.md covers the Finder Share extension, sandboxed staging, awaited sending and cleanup.
- docs/design/device-identity.md covers SPKI pins, persistent keys, local unpair/rebind and asymmetric pairing recovery.
- docs/design/wireless-adb.md covers identity association, live USB network state and idempotent TCP setup.
- docs/device-protocol.md covers transport ownership, authentication, framing, transfers, discovery, authorization and compatibility fixtures.
- docs/design/desktop-link-auth.md covers desktop link recovery and legacy authentication.
- docs/design/official-migration.md covers identities and packaging.
- docs/device-controls.md and docs/device-presentation.md cover negotiated features.
