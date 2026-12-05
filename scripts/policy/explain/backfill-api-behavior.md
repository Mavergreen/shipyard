# backfill-api-behavior

State: implemented for the four measured Recaulk APIs on native Mavericks.

Contract: A family backfill matches documented real API behavior and forwards to a system implementation where available, excluding header-inline and data symbols from generic forwarding.

Home: `scripts/policy/recaulk-backfill-behavior.sh`.

Run `sh scripts/policy/recaulk-backfill-behavior.sh PACKAGE EXPECTED_SHA256
NEW_REPORT` on the native test host. Supply a selected package and its trusted
SHA-256 from the release context. The explicit invocation runs a fixed probe
linked against the selected package's libraries in scratch. Its report binds
the package and library digests to the native static and dylib results.

The native `tests/recaulk-backfill-runtime-test.sh` fixture extracts the pinned
Recaulk package into a temporary volume and runs linked programs on Mavericks.
It measures `strtonum` parsing and errors, `aligned_alloc` alignment and invalid
inputs, and `preadv`/`pwritev` positional and short-transfer semantics in both
library forms. The fixture checks which dylib dyld actually loaded.

For Recaulk `20261201.1` at source
`1ade7d41ea3705507fa7756f6df9d80d1fe1e4bb`, the released product's fuller tests
for the same APIs passed on Mavericks 10.9.5 against the static archive and
dylib extracted from the published package. That package's SHA-256
`e15af0d3766a9165e69ffe91e4069f70df9bc0b0d75fb6ab3e12b50e39702886` matches
the published checksum list and asset metadata. The remaining API contracts,
newer-system forwarding branches, and header-inline and data-symbol
classification require separate evidence.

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
