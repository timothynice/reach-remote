# Build native mobile apps with ReachKit

Reach has two responsibilities: remote desktop, and a reusable connection layer
for native apps that control services on a Mac. **The Mac must be awake, logged in,
reachable and running Reach.** Local connections need no account or server.
Optional remote connections use a relay you operate. There is no iCloud or cloud
library synchronization.

## Product boundary

ReachKit supplies discovery, authenticated pairing, encrypted transport, saved-Mac
routing, versioned service requests and file transfer. The Mac Reach host enforces
service consent and delegates to the installed Mac app. Your mobile app supplies
its own native navigation, controls, library presentation, accessibility and export.

Stud0Gen is the first service. Its production iOS app belongs in the **Stud0Gen repository**, with
its own native product UI. `iOS/GenerationView.swift` in this repository is an
integration test interface. `Stud0GenPhone` is a test harness, not the product's
shipping target. Do not move Reach's desktop UI into the Stud0Gen app or continue
product design in this repository.

The released Mac host recognizes `stud0gen`, protocol version 1. Other services
require reviewed host code, protocol definitions and consent changes, followed by
a new host release. Reach is not a dynamic plugin loader, arbitrary shell-command
endpoint, general filesystem browser or built-in MCP server. AI coding assistants
can consume the source and documentation; they receive no automatic device access.

## Add the package

Requirements: macOS 14+, iOS/iPadOS 17+, Swift 5.9+, full Xcode and an Apple signing
team for physical-device builds. The maintained project uses XcodeGen. Source is
MIT licensed; review SECURITY.md before using the custom protocol on sensitive
systems. It has not received an independent security audit.

In Xcode, add `https://github.com/timothynice/reach-remote.git` as a Swift package
and select the **ReachKit** product. Pin a reviewed release or commit. For sibling
checkouts during development, use a local package dependency on the Reach repo.
The package root is `Package.swift`; it has no dependency on `GenerationView`.

In the app's Info.plist, declare `NSLocalNetworkUsageDescription` and add
`_reach._tcp` to `NSBonjourServices`. Keep a stable app-specific identity namespace,
bundle identifier and signing team. Changing them can require new pairing.

## Own the connection lifecycle

Use one `ReachPeer` on the main actor, with role `.client`. Set `serviceOnly = true`
**before connecting**. That is authenticated and persisted at pairing; changing
it later cannot upgrade a service-only identity to desktop control.

```swift
let peer = ReachPeer(role: .client, name: "My native app",
                     storageNamespace: "com.example.myapp.reach.identity")
peer.serviceOnly = true
let connection = ReachServiceConnection(peer: peer)
let transfers = ReachServiceTransfers(connection: connection)
peer.onAuthenticated = { connection.authenticated() }
peer.onDisconnected = { connection.disconnected() }
peer.onMessage = { message in
    if case .serviceResponse(let response) = message {
        connection.receive(response)
    }
}
peer.browse()
// Present peer.discoveredHosts and connect(to:) after the user selects a Mac.
// Present peer.pairingCode and call approvePairing() only after code comparison
// and explicit user approval. Offer rejectPairing() too.
```

Own these objects for the app session and avoid callback retain cycles in your
session object. Forward lifecycle events exactly once. `ReachServiceConnection`
does not install or replace `ReachPeer` callbacks. If using `ReachServiceClient`,
forward to that client's `authenticated()`, `disconnected()` and `receive(_:)`
instead; it owns its connection and transfer objects.

`ReachPeer.onAuthenticated`, not discovery, socket attachment or a matching name,
is the point at which service calls are allowed. `connection.available` also
checks negotiated service support. `connection.hostID` is the authenticated Mac
fingerprint for namespacing local receipts/files.

`SavedMacStore` and `ReachAutoConnector` provide saved identity pinning and
nearby/relay selection. See `PhoneSession` for foreground/background retry policy;
that policy is app code, not an always-running iOS background connection. Do not
start a second `ReachPeer` for service traffic or overwrite existing callbacks
without routing their existing responsibilities.

## Request authorization

```swift
let access = try await connection.access()
if !access.scopes.contains(.catalog) {
    // Explain that the person must approve Stud0Gen access in Mac Reach.
    // Query access again after approval; never approve for them.
}
let models: [ReachRemoteModel] = try await connection.request(
    "models", ReachServiceAccess(scopes: []), as: [ReachRemoteModel].self)
```

Pairing establishes identity, not app permission. `access` returns granted scopes;
it requests Mac-side consent when access is missing. The current Mac UI approves
all five Stud0Gen scopes together. Each operation is checked against its scope,
and the Mac can revoke service access independently from pairing. Missing scope,
revocation and helper failures are errors, not permission to fall back to desktop
input or another identity. Recheck access after reconnect or denial.

| Operation | Body | Response | Required scope |
| --- | --- | --- | --- |
| `access` | `ReachServiceAccess(scopes: [])` | `ReachServiceAccess` | Authenticated pairing |
| `models` | `ReachServiceAccess(scopes: [])` | `[ReachRemoteModel]` | `catalog` |
| `submit` | `ReachGenerationRequest` | `ReachRemoteJob` | `generate` |
| `status`, `cancel` | `ReachJobID` | `ReachRemoteJob` | `jobs` |
| `jobs` | `ReachServiceAccess(scopes: [])` | `[ReachRemoteJobSummary]` | `jobs` |
| `upload` | `ReachUploadChunk` | `ReachTransferReceipt` | `upload` |
| `references` | `ReachServiceAccess(scopes: [])` | `[ReachReferenceInfo]` | `upload` |
| `deleteReference` | `ReachJobID` (reference UUID) | `[ReachReferenceInfo]` | `upload` |
| `download` | `ReachDownloadRequest` | `ReachDownloadChunk` | `download` |

`ReachServiceConnection.request(_:_:as:)` throws for connection changes, remote
errors, unsupported operations, oversized bodies, timeout, decoding and Task
cancellation. It has a 25-second request deadline and at most 64 outstanding
requests. The request envelope correlation UUID is different from the durable
job UUID. Requests are not automatically retried. Services v1 supports Stud0Gen's
listed operations; a string operation is not an arbitrary command escape hatch.

## Submit once and recover

Persist an immutable `ReachGenerationRequest` and its UUID in local app storage,
scoped to `connection.hostID`, **before uploading or submitting**. Select a model
and supported defaults from the Mac catalog. The phone does not own a model list.

```swift
let job = try await connection.request("submit", savedRequest,
                                       as: ReachRemoteJob.self)
let status = try await connection.request("status", ReachJobID(savedRequest.id),
                                          as: ReachRemoteJob.self)
let cancelled = try await connection.request("cancel", ReachJobID(savedRequest.id),
                                             as: ReachRemoteJob.self)
```

On timeout/disconnect, the outcome may be uncertain. Reconnect to the same pinned
Mac, query `status` for the saved UUID, and resume or resubmit the **same** request
if needed. Never create a new UUID as an automatic retry. The host writes durable
ownership receipts and maps the verified client identity plus UUID to a stable
backend UUID. Changed payloads for the same job ID are rejected. The native Mac
app owns its GPU queue/history and performs the inference.

Jobs continue when the phone disconnects. Poll authoritative status while the app
is active; there is no service push-progress stream or promised iOS background
execution. `Task.cancel()` cancels a local RPC/transfer wait; use the explicit
`cancel` operation to request Mac job cancellation, then observe terminal status.
The latest 20 owned jobs are available through `jobs`; this is not a Mac library
sync API. Cancellation is stateful, not merely a dismissed progress indicator.

`ReachServiceClient` is an optional observable Stud0Gen convenience client with
persistent pending intent, polling and job selection. It exposes UI-facing state
and messages, and its methods handle errors into `message`. Stud0Gen can use the
throwing `ReachServiceConnection` and `ReachServiceTransfers` directly for its own
state/error model. Neither requires Reach's test screen.

## Transfer references and results

```swift
try await transfers.uploadReference(id: referenceID, png: pngBytes) { done, total in
    // Update native upload progress.
}
let localResult = try await transfers.downloadResult(id: jobID, to: appLocalURL) {
    done, total in // Update native download progress.
}
```

References must be valid PNG data, at most 20 MiB, 8192 pixels per edge and
33,554,432 pixels in total. The
host verifies content and SHA-256. Reuse the same reference UUID and bytes on
resume; the host acknowledges its existing offset. Up to 16 staged references
per device are accepted. Uploads/downloads use 256 KiB encrypted chunks inside
Reach's AEAD records, including over the optional WSS relay.

Results are owned completed PNG/MP4 outputs, at most 512 MiB. The destination is
an explicit app-local file URL, not a remote path. Use a unique destination per
host/job and serialize writes to that URL. A `.part` file retains acknowledged
local bytes across interruptions; the transfer resumes by offset and verifies
the complete SHA-256 before replacing the final file. On checksum failure the
partial is discarded. Cancelling the Task preserves an incomplete partial and
never cancels the Mac job. One transfer per transfer object runs at a time.

Unused partial references expire after one day; completed unpinned staging after
seven days. Pending/unconfirmed jobs pin their references. The client may list and
delete unpinned staging; Mac Settings can clean expired staging. Native Stud0Gen
originals and outputs are outside this cleanup boundary. Download/export is an
explicit local copy. If the user exports to Photos, their system Photos settings
apply; Reach does not introduce a cloud library.

## Add another Mac app

1. Define a fixed service identifier, versioned Codable messages, bounded operations
   and service-specific scopes. Extend negotiated capabilities/validation without
   changing the desktop wire behavior for older clients.
2. Add an allowlisted Mac adapter and explicit consent UI. Dispatch only after
   authentication and verify ownership on every operation. Grant storage must be
   isolated per service as well as authenticated identity; do not reuse Stud0Gen's
   default grant namespace for a different app.
3. Invoke the app's supported local API/helper with structured arguments. Do not
   accept executable names, shell strings, arbitrary paths or model file bytes.
4. Preserve durable operation identities, cancellation receipts, quotas, path
   confinement and reconnect behavior. The Mac app remains authoritative.
5. Add scope-denial/revocation, cross-device isolation, lost-reply/crash recovery,
   transfer integrity and real encrypted LAN/WSS integration tests. Build a native
   mobile UI in that product's repository. Release the updated host before clients
   depend on its new service.

This is an extension path, not a claim that unmodified Reach 1.1 discovers arbitrary
apps. One host currently accepts **one active phone/app transport**. Disconnect
Reach before connecting the standalone app. Multiple job receipts do not imply
concurrent client support.

## Stud0Gen handoff and verification

Use this document with [pairing/authorization](Pairing.md) and [AI prompts](AIPrompts.md).
The external consumer example in `Tests/ServiceAPITests/Consumer.swift` typechecks
against the actual public ReachKit module. `scripts/test-service-api.sh` checks it;
`scripts/test-services.sh` exercises the adapter through real encrypted peers,
including dropped replies and process crashes. `scripts/test-services-relay.sh`
repeats service lifecycle/transfer behavior over a local TLS WSS relay.

Physical iPhone acceptance confirmed generation, both-device progress, reference
upload, download/preview, cancellation and reconnect recovery with the same job.
The screen inside Reach supplied this acceptance evidence. It does not establish
Stud0Gen's product UI, a standalone shipping app, physical iPad behavior, or physical
cellular service acceptance. A separate Mac clean-install/upgrade test and an
independent protocol security review remain open.
