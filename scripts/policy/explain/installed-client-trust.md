# installed-client-trust

State: implemented by the shared signing trust check before the appcast is
written. The check reads the packaged updater and verifies the new signature
against the key shipped in the live feed's single enclosure. A first release
uses the new updater's key. An unreadable or ambiguous package or feed blocks
the operation. The explicit public-key route is available for a readable
package with no Sparkle updater.

Home: `scripts/assert_update_trusted.sh`. Tier: operation.
Fixtures: `tests/assert_update_trusted.bats` and `tests/updater_pubkey.bats`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### sparkle-updater:22 (2268–2276)

Binding: Finding: installed-client-trust: verify new signature with key of updater in live feed enclosure pkg before emitting appcast; 404 first release uses new pkg key, unreadable feed fails closed.

> - **A signature must satisfy the clients ALREADY INSTALLED — checked before the appcast exists.** A
>   Sparkle client verifies against the `SUPublicEDKey` of the updater it has, which came from the pkg
>   the feed offered last time: not the repo's `.pub`, and not the key the new pkg ships.
>   `ed25519-sign`'s self-check can't see a mismatch (it checks against the public half of the key it
>   was handed), so `sign_and_appcast.sh` runs `assert_update_trusted.sh` after signing: it reads the
>   new pkg's `SUFeedURL`, fetches that live feed's enclosure pkg, and `ed25519-verify`s the new
>   signature against *that* pkg's updater key (`updater_pubkey.sh` reads a pkg's key and feed). No
>   appcast is emitted on a refusal. A first release (feed 404) is checked against the new pkg's own
>   key; a feed that can't be *read* fails closed rather than pretend to be a first release.

A bridge signed by the installed key can carry a different key for the
following release.
