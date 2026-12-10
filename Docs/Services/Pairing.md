# Pairing and authorization across native apps

## What works today

Each signed iOS app installation has its own Reach identity in device-only
Keychain storage. Reach and an H3Local-built Stud0Gen app use the same pairing
protocol, but **pair independently** with the Mac. Pair once for each app, compare
the six-digit codes on both devices and approve only a match. Then approve the
app's requested service access on the Mac. An existing desktop pairing does not
give another signed app its identity, saved Macs or service grants.

Use a stable app-specific `ReachPeer.storageNamespace`; a string namespace is not
an Apple Keychain access-group entitlement. Giving two apps the same namespace
alone does not share their Keychain items. ReachKit does not configure cross-app
credentials or entitlements automatically.

Identity/trust and service grants are separate. A service-only pairing persists
its restricted authority on the Mac; a client cannot change a flag on reconnect
to obtain desktop control. Service consent is bound to the authenticated key
fingerprint. The current consent UI grants Stud0Gen's five scopes together.
Revocation blocks subsequent service requests; it does not automatically cancel
accepted native Mac jobs. Losing the phone or reinstalling with a new identity
can require new pairing and does not transfer ownership of prior jobs.

The host accepts one active phone/app connection. Close the previous connection
before switching clients. Neither shared credentials nor concurrent connections
are currently implemented. No iCloud or account-based trust sync is used.

## Path to shared device authorization

A future same-team app suite can reduce repeated pairing, but needs an explicit
security and migration design. Do not implement it by copying keys through files,
URLs, clipboard, user defaults, a cloud account or a relay.

1. Choose the shared identity model. Sharing one signing key is simple, but the
   present host can no longer distinguish apps by authenticated identity. It would
   collapse per-app grants and job ownership unless a separate authenticated app
   identity is added. App bundle names or self-claimed IDs are not proof.
2. Prefer a device trust root with distinct per-app keys and narrowly scoped signed
   delegations. The delegation must bind device/app keys, intended host/service,
   scopes, authority type, expiry and revocation. A service-only delegate must never
   inherit desktop authority. The host must validate the delegation, not trust a
   client assertion that it belongs to the suite.
3. If using a shared Keychain access group for same-team apps, provision explicit
   entitlements in both apps and update Keychain queries to use `kSecAttrAccessGroup`.
   Reach's current store does not do this. Preserve device-only accessibility;
   do not enable synchronizable Keychain. Access-group membership alone does not
   replace per-app authorization or a consent policy.
4. Migrate existing independent pairings without resetting trust silently. The user
   must approve the new relationship. Keep existing desktop/service-only authority,
   preserve owned job mapping deliberately, and define how old grants are revoked.
5. Test delegation forgery/replay, cross-service and cross-host confusion, app removal,
   key rotation, expiration, lost-device revocation and downgrade behavior. Version
   capabilities and keep old clients safe. Obtain independent security review.

Shared device authorization is a planned extension. It is not a prerequisite for
shipping a standalone native client today: independent pairing already works.
