# Prompts for AI coding assistants

These are coding instructions for your own checkouts. They do not grant access to
a Mac, pairing secrets or service scopes. Reach is not an MCP server or a hosted
AI service. Human code comparison and Mac consent remain required.

## Build the standalone Stud0Gen iOS app

```text
Work in the Stud0Gen repository. Build the standalone native Stud0Gen iOS product
using ReachKit from https://github.com/timothynice/reach-remote as a pinned Swift
package dependency. Read Docs/Services/Integration.md, Pairing.md and AIPrompts.md
in Reach first, plus the actual package source and external consumer example.
Treat Reach's GenerationView and Stud0GenPhone target as test harnesses only.
Do not develop the Stud0Gen product UI in Reach or copy its desktop UI.
Use service-only ReachPeer, ReachServiceConnection and ReachServiceTransfers.
Own lifecycle routing and a stable app-specific identity namespace. Preserve
normal code comparison, explicit Mac consent and independent app pairing.
Build native model selection, settings, reference import, progress, cancellation,
result preview/export and reconnect UI in Stud0Gen. The Mac remains authoritative
for models, jobs, queue and original files. Persist job intent before send and
resume the same UUID after uncertainty. Do not add iCloud/cloud library sync,
hosted inference, arbitrary shell commands or automatic new-job retries.
Document current service/transfer limits and one active client. Test against a
running compatible Mac host; distinguish actual device evidence from fixtures.
Do not claim shared device authorization or add shared credentials as a shortcut.
```

## Integrate another app

```text
Review ReachKit's public APIs and Docs/Services/Integration.md and Pairing.md.
I want a standalone native mobile client for [APP] to control [OPERATIONS] on
my Mac through Reach. Review the Mac app's supported local API first. Explain
which transport/pairing components are reusable and what new service protocol,
host adapter, service-isolated grants and mobile code are required. Reach 1.1
only has the Stud0Gen service; do not claim arbitrary adapters already work.
Implement bounded versioned requests and explicit consent, job/file ownership,
durable idempotency and cancellation where relevant. Keep the Mac authoritative.
Preserve desktop compatibility and service-only restrictions. Do not accept
client-supplied paths, executable names or shell strings. Build product UI in
that app's repository. Add denial/revocation, cross-client isolation, reconnect,
lost-reply and encrypted transfer tests. Keep secrets out of source and logs.
```

## Review an integration before release

```text
Review this ReachKit consumer against the actual pinned package source and
Docs/Services/Integration.md and Pairing.md. Check lifecycle callbacks, code
comparison, identity pins, service-only intent, scoped consent, revocation,
per-host local storage, immutable job IDs, uncertain-submit recovery, explicit
Mac cancellation, transfer bounds/checksums and local Task cancellation.
Check that product UI stays in its own repository and grants are service-isolated.
Confirm there is no cloud library sync, automatic permission approval, arbitrary
command/path endpoint or assumption that apps share pairing. Report evidence,
untested device/network routes and security risks separately. Do not treat a
successful build or fixture as an independent audit or physical acceptance.
```

## Plan shared device authorization

```text
Design, but do not silently deploy, shared device authorization for a same-team
native app suite using Reach. Read Docs/Services/Pairing.md and inspect current
Keychain and host ownership code. Compare shared identity against a device-root
plus per-app delegation model. Preserve per-app/per-service scopes and the
service-only/desktop authority boundary. Specify signed host-bound delegations,
expiry/revocation, entitlement/query changes, existing-pairing/job migration,
capability negotiation and adversarial tests. No key copying via files, URLs,
clipboard, relay or cloud, and no synchronizable Keychain. Identify decisions
requiring user consent and independent security review before implementation.
```
