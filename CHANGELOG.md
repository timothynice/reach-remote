# Changelog

## 1.0.1 — Mac companion release

- Pause permission and clipboard polling when the Mac host is idle; retain event-driven discovery and configured remote access.
- Load display/capture resources only for authenticated sessions and release them on disconnect, pause, sleep, or capture failure.
- Release closed settings/panel view trees, avoid redundant scroll/layout updates, and keep Keychain reads out of UI rendering.
- Add timer lifecycle, repeated encoder teardown, and stale-error regression checks plus an isolated idle UI benchmark.

The Mac companion is available as a signed, notarized 1.0.1 download and works with the public iPhone/iPad App Store app, version 1.0. Mobile 1.0.1 remains an internal TestFlight candidate. No quantified long-term RAM, battery, or latency improvement is claimed.

## 1.0 — Public release

Free universal iPhone/iPad App Store client, signed/notarized Mac companion, guided Mac setup, persistent local/relay routing, and public setup/privacy/support pages. Optional remote access uses a relay operated and funded by the user.

## 0.1.0 — Developer preview

Initial source release of Reach, a native portrait-first Mac remote desktop client for iPhone and iPad.

- Mac menu bar host with ScreenCaptureKit, VideoToolbox H.264 and supported mouse/keyboard input APIs.
- Portrait pan/zoom, caret-aware keyboard, modifier shortcuts and overlay variable-speed scroll rail.
- Monitor browser with per-display placement, precision cursor and explicit clipboard controls.
- Authenticated pairing, persistent identity-pinned trust, Bonjour discovery and automatic nearby/self-hosted relay connections.
- Optional constrained Node relay with registered-room access and self-hosting instructions.
- Native protocol/transport/codec/geometry tests and unsigned Release CI.

Developer installation requires Xcode and your own signing team. A maintainer-hosted relay is not included. Physical iPad interaction, independent security review, sustained performance and broader network/device testing remain open; see Docs/Status.md.
