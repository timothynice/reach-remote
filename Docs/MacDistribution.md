# Mac host distribution

[Download Reach 1.1.0](https://github.com/timothynice/reach-remote/releases/tag/v1.1.0)
for macOS 14 or later, Apple silicon and Intel. The app and disk image are
Developer ID signed, notarized by Apple and stapled. No automatic updater is included.

Quit Reach before replacing the app in Applications. Open the DMG, drag Reach to
Applications, then open it. Existing stable identities and preferences are retained;
recheck system privacy grants after updating. Do not disable Gatekeeper to install.
Desktop control requires Screen Recording and Accessibility. Service-only clients
use authenticated service consent and do not start desktop capture/control.

Mac 1.1 retains desktop compatibility with Reach iOS 1.0 on the App Store.
ReachKit source clients can request Stud0Gen v1. The Stud0Gen screen/standalone
target in this repository are test harnesses, not a shipping standalone product.
See the [integration guide](Services/Integration.md).

The Mac must be awake, logged in, reachable and running Reach. Stud0Gen generation
also requires its installed native app, compatible Stud0GenControl helper, configured
engine and local models. Models are not included in the Reach download. macOS may
ask Stud0Gen for access to the drive storing its models; only grant intended access.
The host does not install another Mac app or provide a hosted relay.

To verify the public package without running it:

```sh
scripts/verify-public-mac.sh v1.1.0
```

This downloads the published DMG/checksum, checks SHA-256, Developer ID/team,
hardened runtime, stapled tickets, Gatekeeper and universal architecture, mounts
read-only and detaches on exit. It does not establish clean-machine first-run
permissions or an independent security audit. A separate Mac installation test
remains open. Notarization is not a protocol audit.
