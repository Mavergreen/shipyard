# backfill-forwarding

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/policy/decisions.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:4 (540–543)

Binding: Finding:  backfill-forwarding/shared-fix-ownership: first offer generally useful C symbol backfill upstream MacPorts; accepted fix propagates via Recaulk ingredient bump.

> 1. **Offer it to the real upstream** -- `github.com/macports/macports-legacy-support` (the MacPorts
>    project). This is the only true "upstreaming"; if accepted it reaches the whole family through the
>    normal Recaulk ingredient bump, zero family maintenance. Best for a genuinely-general C
>    symbol back-fill.

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:8 (554–560)

Binding: Finding:  backfill-forwarding: forward to system where available, exclude header-inline and data symbols; NEW backfill-api-behavior: match documented real API; build-equivalence and clang22-every-host for Recaulk cross-host bytes; NEW recaulk-clang-cycle-break: exclude clang22 pin from declared state and repackage trigger to prevent reciprocal releases.

>    Every back-fill defers to the system's implementation when the running macOS has one, through a
>    generated forwarding layer, so a back-fill source holds only the 10.9 implementation; header-inline
>    functions and data symbols are not forwarded. A back-fill matches the real API's documented behaviour;
>    a deviation is a bug. Recaulk builds with clang22 and the pinned SDK, and its Linux and native 10.9
>    builds are byte-identical. clang-22 ships Recaulk, so Recaulk keeps its clang22 pin out of its declared
>    state and its repackage trigger: a clang22 bump reaches Recaulk at its next release for another
>    reason, and the two never release each other.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
