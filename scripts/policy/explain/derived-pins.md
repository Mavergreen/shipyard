# derived-pins

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-ingredient-pins.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `renovate-automerge:20` (lines 638–642): **Every build ingredient must be able to auto-update — wire a customManager when the standard managers don't reach it.** An ingredient nobody tracks goes stale silently and nothing reports it: swift-runtime pinned `swift-toolchain` at `6.3.
- `renovate-automerge:21` (lines 644–646): **A pinned hash is usually what blocks the bot.** A hash can only vouch for bytes someone has already seen, so every bump needs a human to paste a new one — which is exactly the step automation cannot take. Two ways out, both in use here:
- `renovate-automerge:22` (lines 648–654): - **Verify against upstream's own published `SHA256SUMS`** for the pinned release. That vouches for a version that does not exist yet, so Renovate only has to move the *ref*. container-tools does this for the golang toolchain; swift-runtime
- `renovate-automerge:23` (lines 655–656): - **Verify by signature** where upstream publishes no checksums file: swift-toolchain checks the swift.org `.pkg` against its **signer identity**, which is stable across releases.
- `renovate-automerge:24` (lines 658–660): **Derive, never repeat, anything computable from a pin.** `SWIFT_TAG="swift-${SWIFT_VERSION}-RELEASE"`, not a second literal — Renovate rewrites one line, and a repeated value left behind builds something other than what the pin names. Both

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
