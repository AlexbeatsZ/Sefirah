# K70 to Mac clipboard recovery — 2026-12-01

Observed on Mac, approximately 15:15–15:18 PST (America/Los_Angeles). The phone clock uses CST and showed December 2; the times below use the Mac/client timezone.

## Findings

- Mac runs desktop 3.2.0.18/build95. K70 runs Android 3.2.0.11/code49. Both management APIs report their existing paired connection authenticated and connected.
- Mac's K70 settings have ClipboardReceive=true and ClipboardSend=true. Phone preferences have clipboardWorkerEnabled=true, rootClipboardEnabled=true and clipboardSync for Mac=true.
- Phone management reports rootClipboardStatus=Unavailable. The main application PID is 6239 with a foreground NetworkService, but no sefirah_root_clipboard/sefirah_worker process exists. Android ClipboardService logs deny background clipboard reads to com.castle.sefirah.
- APatch's current package_config retains com.castle.sefirah with allow=1, UID 10252. No grant was added or edited. Phone uptime was approximately 50 minutes; Mac authenticated K70 at 14:28 PST after the current phone startup.
- Android WorkerManager.reconcile and ClipboardWorkerSession.finish explain why the unavailable state persists: failed root launch exhausts attempts for the unchanged enabled/preferRoot mode. Ordinary connection activity with that same mode does not reset the attempt budget. This is an observed recovery limitation, not proof of the original launch failure's cause.
- Retained phone logcat does not contain the initial root-launch failure. Root readiness timing at boot, launcher exit and other startup failures cannot be distinguished from the available evidence.

## Recovery and verification

At approximately 15:17:56 PST, used the existing Android management options API to set rootClipboard=false and then restore rootClipboard=true. This resets the worker session while preserving its final settings. Mac's existing ADB fallback briefly launched a legacy worker during the transition; the root worker then registered successfully.

- Phone reports rootClipboardStatus=Ready; shell-owned sefirah_root_clipboard PID 24478 exists.
- Main phone application remains PID 6239. Mac, OMEN, ROG and Pad 6 Pro connections remain online. The existing phone ID and public identity fingerprint match the pre-recovery snapshot.
- No app restart, reinstall, re-pair, root-policy edit, proxy change or clipboard-content overwrite was used.
- User performed an ordinary phone copy. Mac logged `Clipboard content set from Meta-Redmi K70. Type: String` at 15:19:16.604 PST; actual phone→Mac recovery passed without reading the clipboard contents into the task.

## Android 3.2.0.12 fix and deployment

After the user requested a durable fix, implemented bounded recovery in the Android repository. Confirmed-authorized launcher/registration failures and su process creation failure can retry after 5/15/45 seconds (four attempts). Unconfirmed authorization stops retries; opt-out cancels pending work and revokes tokens. A worker surviving 60 seconds resets the rapid-failure budget. Status adds nullable rootClipboardFailure.

- Features 20 and network 20 host tests pass, including authorization outcome classification, denied/timeout prompt suppression, backoff deadlines/exhaustion, fresh tokens, opt-out, stale completions and stable-worker budget reset.
- Android source fix committed/pushed as 834c7cb on codex/personal-root-clipboard. Pre-release v3.2.0.12 is published; GitHub reports Sefirah-Android-3.2.0.12.apk uploaded, 12,309,943 bytes.
- Final Release build passes. APK signer matches 3.2.0.11. Installed 3.2.0.12/code50 on K70 with `adb install --no-incremental -r --user current`.
- Existing device ID/public fingerprint, firstInstallTime, five peer IDs/pins and storage URI match the pre-upgrade snapshot. All four reachable peers reconnect; rootClipboardStatus=Ready and rootClipboardFailure=null.
- Two separate SIGKILL tests targeted only the shell-UID root helper. ADB shell could not signal the helper's SELinux domain, so the existing authorized shell/root command sent the signals. No grant database was changed. Recovery was observed in 6.58 and 6.67 seconds, with worker PIDs 26953→27159→27256. Both passed through Unavailable/worker_died and returned to Ready/null. Main app PID26868 and four online peer connections remained unchanged.
- Requested one additional phone copy after upgrading and testing recovery. Post-upgrade actual clipboard acceptance is pending at this revision.

The initial startup failure's exact cause remains unproven. No phone reboot, root-manager authorization failure injection, overnight Doze test or tablet update was performed for this fix.
