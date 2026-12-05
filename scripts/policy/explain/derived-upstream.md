# derived-upstream

State: implemented for a tracked upstream derivation hook and source-bound configure sites.

Runner: `shipyard-check` uses `scripts/policy/rules/derived-upstream.sh`. Tier: checkout.

The native reader binds the tracked hook's write to `UPSTREAM_VERSION` in its
own checkout. A direct product CMake configure requires earlier required
derivation in the same job and checkout. A new checkout clears earlier
derivation evidence. Tracked shell wrappers that can configure before a
verified derivation require a separate source binding.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:26 (889–892)

Binding: Finding: derived-upstream: if upstream derives from pin, tracked build/ or scripts/derive-upstream-version.sh writes UPSTREAM_VERSION before any CMake configure.

> - **Where the upstream comes from a pin rather than a committed file**, the repo has
>   `build/derive-upstream-version.sh` or `scripts/derive-upstream-version.sh` writing `UPSTREAM_VERSION`
>   (ed25519: the pinned commit's date; tailscale: upstream's own `VERSION.txt`; the swift repos: their
>   `SWIFT_VERSION` pin). It must run **before anything configures CMake**.

Run `shipyard-check --list` for the current registry state.
