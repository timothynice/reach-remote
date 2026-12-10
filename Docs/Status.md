# Release status — 1.1

Reach is functional software with a native Mac host and universal iPhone/iPad client. The maintainer has used a physical iPhone for desktop viewing, pointer/keyboard control, caret visibility, scrolling, monitor switching, foreground reconnection and cellular relay access. Automatic saved-Mac routing has owner-reported acceptance. That does not validate every device, application or network.

## Automated evidence

The verification gate exercises authenticated real TCP/WSS transport; pairing, trust, revocation and pinned destinations; adversarial framing/payload cases; actual H.264 encoding/decoding; viewport/focus/display/scroll geometry; retry cancellation/coalescing; and relay forwarding/resource limits. All three native Release targets compile with full concurrency checks and Swift warnings as errors. CI does not carry signing or relay credentials.

## Open validation

- Fresh clone/build using another developer's team and a second Mac; permission and update behavior with stable signing.
- Physical iPad control, hardware keyboard, live multitasking/resizing and broader phone sizes.
- VoiceOver and Dynamic Type device acceptance. Labeled controls do not make remote macOS content semantically accessible through iOS VoiceOver.
- Sustained sessions, measured input-to-visible latency, energy/thermal/battery use, adverse networks, sleep/wake and network switching.
- Broad third-party Mac Accessibility compatibility for caret geometry and scrollability hints.
- Independent protocol/security review, fuzzing, sustained relay load and operational abuse testing.

## Deliberate boundaries

No account, public hosted relay, public TestFlight enrollment, automatic Mac updater, remote wake, pre-login/FileVault access or private virtual-display creation is included. Remote transport is outbound WSS relay rather than ICE/STUN direct traversal. Video uses H.264; HEVC is not implemented. Clipboard transfer is explicit/opt-in. The scroll rail controls speed and direction, not absolute document position.

Local use needs no relay. Self-hosted remote use requires a public TLS endpoint and ongoing server/dependency maintenance. Keep resource limits conservative and monitor bandwidth before adding users. Reach does not operate a managed relay service or promise the availability of a relay operated by someone else. The free mobile 1.0 release is available on the [App Store](https://apps.apple.com/app/id6834884206). New source changes and internal beta candidates do not automatically update the public binary.

## App services and package boundary

ReachKit exports UI-independent ReachServiceConnection and ReachServiceTransfers,
plus the optional observable Stud0Gen reference client. The built-in host adapter
supports Stud0Gen v1 with separate Mac consent, device-owned job receipts and
bounded encrypted transfer. Other services require code and host release changes.
See [integration APIs](Services/Integration.md) and [pairing](Services/Pairing.md).

Owner-reported physical iPhone acceptance covered generation/progress, selected
photo references, result download/preview, cancellation and reconnect recovery.
Tests cover lost replies, six process-crash boundaries, reference quota/expiry,
owned-job isolation and encrypted local TCP/TLS WSS. These do not establish
physical iPad or cellular service acceptance or a standalone product UI.

Apps pair independently; shared device authorization and concurrent clients are
not implemented. The custom protocol still needs independent security review.
