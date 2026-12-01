# macOS Finder sharing

## Scope and UX

The native `com.castle.sefirah.share` Share extension appears as Sefirah in
Finder's Share menu. It accepts 1–100 ordinary local files, including Unicode
names and duplicate basenames selected from different directories. Folders,
symlinks, text and web links are not supported in this version. Runtime validation
explains unsupported selections, even if Finder offers the service for a folder.

The extension prepares files, opens the containing application, and closes.
The main application stays in the background. A separate native AppKit panel
always presents connected devices (a sole device is preselected), with Send and
Cancel buttons. Cold startup allows ten seconds for peer connections. With none connected, an explicit message asks the
user to connect a device and share again. Cancelling device selection discards
the request. Existing main-window visibility is preserved; sharing never calls
the main-window reopen/show path. Device identity, pairing, transport and receiving peers are unchanged.

## Sandbox and durable handoff

The extension is a separate sandboxed AppKit executable. Both it and the
unsandboxed main application carry the application group entitlement
`group.com.castle.sefirah`. The sandbox has only user-selected read-only file
access; it has no network entitlement and never reads the main app's pairing
database/private keys. The existing Local Development Code Signing certificate
and stable identifiers must sign both components. A sandboxed, embedded-Info.plist
probe verified group container access with that certificate on macOS 26.6.2.

Use `containerURLForSecurityApplicationGroupIdentifier`, not a hardcoded home
path. Under the group container, `ShareInbox/<uuid>/<index>/<original-name>`
holds copies. Copy inside the NSItemProvider completion handler, while its file
access grant is alive. Separate index directories preserve duplicate basenames.
Large files need temporary disk space and preparation time; do not advertise
zero-copy sharing. File copies keep provider temporary URLs alive independently
of the extension's lifetime.

If the application is already running, the extension does not reopen it.
Otherwise the extension atomically writes `<uuid>.launch` in the same inbox,
then calls `NSWorkspace.openApplication` with `activates=NO`. The native bridge
consumes fresh launch markers (up to 60 seconds old) at managed entry, before any
window is created, and the main app initializes hidden regardless of its ordinary
login startup setting. Failed launch removes the marker; stale markers are
discarded at the next startup. No global setting or environment is changed.
The SDK explicitly ignores `OpenConfiguration.arguments` from sandboxed callers;
neither arguments nor a per-launch environment value reached the main app in
real sandboxed cold-launch tests. Use the shared marker for this handoff.
`--share-startup` is retained for direct diagnostic launches.
Only after launch succeeds (or the app was already running) does the extension atomically
write `ShareInbox/<uuid>.json` containing version 1 and relative paths/sizes.
Failure or cancellation before publication removes partial preparation and
cannot cause a later surprise send. A filesystem watcher plus a 30-second
fallback scan recovers readiness events, including cold-launch requests.
The consumer starts after app initialization/navigation. It atomically renames
the manifest to `.processing` and serializes requests/device dialogs. Validation
bounds manifest size/count, confines all paths to their UUID/index directory,
rejects symlinks and requires complete file sizes.

The native picker completes a managed Task through a retained C callback; it
does not embed an Uno ContentDialog or activate the main window. The consumer
awaits device selection and existing `IFileTransferService.Send` for every
selected peer before cleanup. Do not switch this to the fire-and-forget
`SendFilesWithPicker`: that would delete staged files before transmission finishes. A process crash
can leave `.processing` jobs; they are not automatically resent (avoids duplicate
delivery). Startup removes abandoned payloads older than 24 hours. Cancelled
preparation is also bounded by this retention policy if the extension is killed.

## Packaging and verification

`tools/assemble-macos.sh` embeds `Contents/PlugIns/SefirahShare.appex`, uses the
system `_NSExtensionMain` entry point, and signs the extension before the app.
Plists/entitlements are in `packaging/macos/sefirah-{share,app}*`. Verify deep
signature validity and `codesign -d -r-` certificate-leaf requirements for both.
Do not change the existing managed assembly name or main bundle identifier.

Run `dotnet run --project tests/Sefirah.MacShare.Regression -c Release` for
handoff validation and cleanup. Build the desktop and compile native code with
`-Wall -Wextra -Werror`. `tools/test-macos-sharing.m` lists registered services
or invokes a real Share operation (`--share` really submits files). System registration and real sharing require an installed
signed app and a logged-in macOS session; a compiled or registered extension
alone does not prove file delivery. Check Finder's Share menu, invocation, cold
launch, device selection/cancellation and receipt on a connected peer.

## References and adaptation

The split between extension and app, application group handoff and containing
app launch follow LocalSend's macOS ShareExtension (reviewed 2026-12-01):
https://github.com/localsend/localsend/tree/main/app/macos/ShareExtension
Its implementation stores file bookmarks; this implementation uses staged
copies to avoid cross-process security-scope/provider lifetime ambiguity.
Source was reviewed for the design; no LocalSend source was copied.

Apple extension data sharing:
https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/ExtensionScenarios.html
When adapting this design to another app, re-review that app's signing,
sandbox/data location and request lifetime instead of copying this document's
assumptions.
