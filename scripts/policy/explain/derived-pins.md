# derived-pins

State: implemented for the known Swift release tag and toolchain package
path declarations checked through the shared ingredient gate.

Runner: `scripts/check-ingredient-pins.sh`. Tier: operation.

For the declared Swift owner selector `pins.env:SWIFT_VERSION`, the shared
ingredient gate reads the pin source as data. It checks that the Swift,
LLVM and swift-cmark release tags follow their respective earlier version
pins, and that configured upstream package paths follow the Swift pin.
The URL path and the asset basename are checked directly. Other
product-specific derivations and upstream checksum verification require
their own evidence.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### renovate-automerge:22 (654–660)

Binding: Finding:  fetch-verified/derived-pins: verify family release assets against published SHA256SUMS, fail missing entry, ref alone updates; preferred for Mavergreen upstream.

> - **Verify against upstream's own published `SHA256SUMS`** for the pinned release. That vouches for a
>   version that does not exist yet, so Renovate only has to move the *ref*. container-tools does this
>   for the golang toolchain; swift-runtime does it for the swift-toolchain build environment. Prefer
>   this whenever the upstream is a Mavergreen repo — `publish-release.yml` regenerates
>   `SHA256SUMS` over everything it attaches, so the file is always there. Fail if the asset is **not
>   listed**, rather than passing an empty expectation to `shasum` — unverified must never look like a
>   pass.

### renovate-automerge:24 (664–666)

Binding: Finding:  derived-pins: derive all computable pin values rather than duplicate literals.

> **Derive, never repeat, anything computable from a pin.** `SWIFT_TAG="swift-${SWIFT_VERSION}-RELEASE"`,
> not a second literal — Renovate rewrites one line, and a repeated value left behind builds something
> other than what the pin names. Both swift repos learned this the same way.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
