# recaulk-clang-cycle-break

State: implemented when rendering current Recaulk release state. Clang input paths must be absent from the declaration and excluded by the native repackage trigger. Historical marker reads remain scoped to their revision.

Contract: Exclude the Recaulk clang22 pin from declared release state and ingredient repackage triggers so reciprocal toolchain/Recaulk rebuilds cannot create an endless release cycle.

Intended home: `scripts/release-state.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:8 (560–566)

Binding: Finding:  backfill-forwarding: forward to system where available, exclude header-inline and data symbols; NEW backfill-api-behavior: match documented real API; build-equivalence and clang22-every-host for Recaulk cross-host bytes; NEW recaulk-clang-cycle-break: exclude clang22 pin from declared state and repackage trigger to prevent reciprocal releases.

>    Every back-fill defers to the system's implementation when the running macOS has one, through a
>    generated forwarding layer, so a back-fill source holds only the 10.9 implementation; header-inline
>    functions and data symbols are not forwarded. A back-fill matches the real API's documented behaviour;
>    a deviation is a bug. Recaulk builds with clang22 and the pinned SDK, and its Linux and native 10.9
>    builds are byte-identical. clang-22 ships Recaulk, so Recaulk keeps its clang22 pin out of its declared
>    state and its repackage trigger: a clang22 bump reaches Recaulk at its next release for another
>    reason, and the two never release each other.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
