# Device transport and compatibility

## Ownership

Windows and macOS share `NetworkService`, TLS validation, UTF-8 framing and file-transfer handlers. Platform services provide native capabilities. Android owns transport sessions in `core/network`; the domain model exposes device data and repository contracts. `DeviceManager.updatePairedDevice(id, transform)` merges individual changes under the repository mutex after startup loading completes.

Each live connection processes application messages in wire order. Desktop sockets feed bounded per-connection queues. Android awaits each inbound handler. Local feature lifecycle uses a thread-safe set of consumers. Clipboard and remote controls retain the Android shell worker independently.

## JSON stream

Control connections carry UTF-8 JSON objects separated by LF. CRLF is accepted. Decode complete byte-framed lines so a multi-byte code point can cross arbitrary socket reads. Unsupported or malformed JSON messages are skipped individually. Desktop queues hold 1024 messages and apply TCP receive backpressure while handlers catch up. Valid large messages and synchronization bursts retain their existing behavior.

`type` is the case-sensitive message discriminator. Enum names remain compatible with the 3.2.0 baseline, including `MediaAction.actionType = Stop`. `Authentication.protocolVersion` is optional and defaults to zero for legacy peers. Version 1 confirms the updated authentication lifecycle. New peers receive one reply per transport. Legacy peers retain the reply-per-burst workaround. Optional `DeviceInfo` extensions negotiate controls and presentation through their own `version` fields. Absent phone numbers preserve saved numbers; an explicit empty list clears them.

Desktop contract fixtures are in `protocol/messages.json`. The same fixtures ship in Android `domain/src/test/resources/protocol-messages.json`. Both production serializers must parse and round-trip every fixture. Copy fixture changes to both repositories and compare the files when releasing them together.

## Authentication and connection replacement

Authentication public keys must match the certificate presented by that TLS connection. Paired devices pin SHA-256 of DER SPKI derived from the stored certificate; same-key certificate renewal is accepted. Read `design/device-identity.md` before changing identity matching or local rebind. An existing PFX that cannot be read causes an error. New identities are written atomically and never replace an existing file.

NetCoreServer 8.0.7 invokes `OnHandshaking` immediately before beginning `SslStream` authentication. `TlsHandshake` uses the captured ExecutionContext to bind certificate validation to that transport. The shared transport regression exercises 24 concurrent mutually authenticated connections. macOS .NET 10 SecureTransport can abort in SSLRead/SSLClose when NetCoreServer sends TLS close-notify while a read is pending. Close each transport once and dispose its captured SslStream before the macOS base disconnect. Application-level Disconnect is transmitted before teardown. Re-run this test when changing NetCoreServer or the runtime.

Desktop registration serializes changes per peer. If opposite-direction desktop links overlap, the link initiated by the ordinally smaller device ID wins. A single reachable direction remains usable. Outgoing peers remain Connecting until authentication succeeds or a ten-second deadline expires. Pinned legacy desktops can still confirm acceptance by sending their first application message.

User disconnects send `Disconnect` before closing transport and suppress retries. Received `Disconnect` applies the same local state without echoing another command. Service teardown on Android releases sockets, discovery and feature consumers. It preserves the distinction between service lifecycle and a manual disconnect.

A manual disconnect holds on both ends until a user explicitly connects again from either end. Discovery, announcements and reconnect loops are automatic and never resume it. An explicit connect sends `Authentication.userInitiated = true` (omitted when false, so legacy peers read false). It clears the dialer's own manual disconnect. A server that is manually disconnected from the dialer accepts it and resumes. Any automatic `Authentication` to such a server receives `Disconnect` and is closed one second later. The dialer then enters the same manual-disconnect state and stops retrying. A desktop dialer treats `Disconnect` before the server's `Authentication` as this refusal, not as legacy acceptance. Peers without `userInitiated` support keep refusing explicit connects to a manually disconnected peer. Refreshing a live link on Android drops it locally without sending `Disconnect`.

## File transfer

New receivers send `start\n` and `complete\n`. Senders also accept legacy fixed ASCII controls without LF. Fragments and multiple controls in one socket read are supported. Readiness is buffered before the send loop starts. Data consists of exactly the advertised byte count for each file. Zero-byte files still exchange both controls.

Waiting for a receiver, a transfer control, or stalled file data is bounded to thirty seconds. TLS connection establishment is bounded to ten seconds. Cancelling a transfer releases its sockets even when coroutine cancellation is already active.

Remote names must be single path components. Reject path separators, drive prefixes, control characters, `.` and `..`. Desktop destinations use exclusive creation with numbered collision suffixes. Failure cleanup deletes only the new incomplete path. Existing destination files are preserved.

## Discovery

Advertise TCP service ports through both SRV and the `serverPort` TXT field. Read `serverPort` when present for compatibility with older desktop advertisements whose SRV port was UDP 5149. Android advertisements that omit the TXT field use their SRV port.

The mDNS instance name is only a hint: a responder renames its instance to `name (2)` after a probe conflict (RFC 6762 §9). Every advertisement carries the device ID in the `deviceId` TXT field. Readers take that field first and otherwise strip a trailing ` (N)` suffix; a renamed own advertisement is still ignored as local. A desktop dial for an unknown discovery ID that authenticates as a paired peer is adopted only when that peer has no live or connecting link and is not manually disconnected; otherwise it is closed at once, because the peer may already have replaced its live link with it.

Windows caches TXT, SRV and IPv4 answers across packets with record expiry. macOS resolves through system Bonjour and expires pending native references after ten seconds. Android retains one callback per discovered service and replaces older endpoint metadata when updates arrive. Invalid UDP datagrams affect only that packet.

Desktop announcements recompute interface broadcasts and paired addresses periodically. Android announcements run only while discovery is active and obey the current trusted-network decision. Stop releases advertisements, multicast locks and UDP sockets.

## Inbound authorization

Android network service and boot receiver are private app components. System boot broadcasts still reach the manifest receiver. Headless management retains its DUMP and shell/root checks.

Android clipboard receive and image transfers check per-device sync settings. Legacy ringer, DND and volume commands check device-control consent. Desktop audio, media and image-clipboard commands check their feature settings. Configured desktop actions require the separate per-device `AllowRemoteActions` opt-in, which defaults to false for existing and new devices.

## Verification

Desktop transport regression links production network, socket, TLS, framing, serializers and transfer handlers. UI, storage adapters and notifications use isolated test hosts. It covers byte splits, shared JSON fixtures, concurrent TLS identities, actual zero-byte/bulk/collision transfers and simultaneous desktop connections. It leaves live app identities and paired-device data untouched.

Android unit regressions cover ordered callbacks, EOF, close from inside a callback, draining disconnect, legacy/new transfer controls, protocol fixtures, reconnection, clipboard worker sessions and existing control/presentation validation.

Physical Windows/macOS/Android interoperability, login with late Wi-Fi, sleep/wake and long locked-device survival require device acceptance in addition to these checks.
