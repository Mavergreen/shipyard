# derived-upstream

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/release-version.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:26 (883–886)

Binding: Finding: derived-upstream: if upstream derives from pin, tracked build/ or scripts/derive-upstream-version.sh writes UPSTREAM_VERSION before any CMake configure.

> - **Where the upstream comes from a pin rather than a committed file**, the repo has
>   `build/derive-upstream-version.sh` or `scripts/derive-upstream-version.sh` writing `UPSTREAM_VERSION`
>   (ed25519: the pinned commit's date; tailscale: upstream's own `VERSION.txt`; the swift repos: their
>   `SWIFT_VERSION` pin). It must run **before anything configures CMake**.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
