# macOS sharing acceptance — 2026-12-01

## Installed build

- Mac: `/Applications/Sefirah.app`, desktop 3.2.0.18 / Mac build94.
- Final package was rebuilt from committed source `1455089` in an isolated
  temporary source snapshot and installed again at 07:15. Concurrent storage
  task changes in the shared worktree are excluded from this release. Final
  startup again logged `background launch=true, main window visible=false`.
- Main identifier: `com.castle.sefirah`; extension: `com.castle.sefirah.share`.
- Both signed by the existing `Local Development Code Signing` identity.
  Deep/strict signature verification passed; both designated requirements
  contain `certificate leaf` and the original signing certificate.
- The system registered and enabled the installed extension with PlugInKit.
  `NSSharingService` enumerated Sefirah for an ordinary local file and invoked it.
  The native smoke host is `tools/test-macos-sharing.m`; this is a real extension
  invocation, not a fabricated shared-inbox request. Finder's right-click menu
  itself was not additionally automated.

## Automated validation

- Release self-contained `osx-arm64` publish passed. Existing Uno/nullability
  warnings remain; no new compile errors.
- All native components compiled with `-Wall -Wextra -Werror`.
- `Sefirah.MacShare.Regression`: 19 checks passed, including Unicode/duplicate
  names, atomic claim, completion/cancellation cleanup, traversal and symlink
  rejection, incomplete files, bounded manifests, schema and abandoned-job pruning.
- `Sefirah.Transport.Regression`: 185 checks passed on this Mac, including real
  zero-byte/bulk handlers and 24 concurrent mutually authenticated TLS links.
- Plists parsed, `bash -n` and `git diff --check` passed.

## Real system and device acceptance

- The sandboxed extension successfully copied the selected file into the App
  Group, launched/handed off to the main app and completed its extension request.
- The separate native AppKit panel exposed connected device checkboxes, Cancel
  and Send. The final build's K70 checkbox was selected and Send was invoked.
- Final build94 log at 07:09:10–07:09:11 America/Los_Angeles:
  `Finder share selected 1 devices for 1 files`, then
  `Finder share completed for Meta-Redmi K70`.
- ADB independently read the received `共享入口测试*.txt` fixtures from K70's
  `/sdcard/Download/sefirah`. Contents matched the source byte for byte. Several
  numbered copies came from successive real implementation checks. Only these
  matching task-created files are removed during final cleanup.
- The shared inbox was empty after receipt and after cancellation.

## Background startup and window acceptance

- The SDK documents sandboxed `OpenConfiguration.arguments` being ignored;
  neither arguments nor the tested launch environment value produced a share
  startup in real extension launches. Those approaches were discarded.
- Final implementation writes a UUID `.launch` marker before a cold launch;
  the main app consumes a fresh marker before building its UI. Failed launches
  remove it; normal startup discards expired markers. No persistent launch
  environment, login preference or proxy setting is changed.
- Final cold launch at 07:02:03 logged:
  `background launch=true, main window visible=false`.
- The native standalone panel was observed through accessibility. Cancel at
  07:04:27 logged `selected 0 devices ... main window visible=false`; temporary
  files and the consumed launch marker were gone.
- During the later warm-send UI test, the main window was already visible when
  selection completed. That observation is not used as evidence of hidden warm
  sharing. The warm extension path itself does not reopen the app or show its
  main window; it publishes directly when the app is running.

## Identity and limits

- Before/after management responses retained the local device ID, current public
  certificate/SPKI and all five saved peer SPKI fingerprints.
- Original private PFX bytes and general settings were compared directly against
  the temporary pre-update backup and were unchanged. No pairing migration or
  peer upgrade was needed. Existing online peers authenticated after startup.
- Final committed-install check retained every original settings key/value and
  private PFX byte, local certificate/identity and all five peer pins. A new
  `StorageConnectionEnabled=true` key appeared from the concurrent storage task;
  it was preserved. Four saved peers were online during the final check.
- First version accepts 1–100 ordinary files; directories and symlinks show a
  clear unsupported-selection error. Text/URL sharing is outside scope. Staging
  copies require disk space. Crash-interrupted claimed jobs are not auto-resent;
  abandoned copies expire on a later startup after 24 hours.
- Reboot/login, sleep/locked continuity, iCloud download behavior, disconnected
  device recovery mid-send and multiple receiving devices were not acceptance
  tested by this task.

Design and reproducible packaging: `docs/design/macos-sharing.md`.
