# compat-symbols

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/assert_binary_compatible.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:29 (234–234)

Binding: Use the shared compatibility guard for floor, recorded SDK and symbols, with Objective-C sends when OBJC_STRICT is requested.

> | `mavericks_assert_binary_compatible` · `MavericksCompatGuard` · `assert_binary_compatible.sh` | proves a built binary is 10.9-safe (floor + recorded SDK + symbol set; with `OBJC_STRICT`, every Objective-C send) | a bespoke compat check |

### build-equivalence-a-10-9-build-a-build-elsewhere-core-invariant:4 (491–493)

Binding: Finding:  compat-floor/compat-symbols: gate every shipped binary for 10.9 floor and unavailable imports using shared guard or equivalent.

> - **Gate on the compat guard** (`mavericks_assert_binary_compatible`): fail the build if any shipped binary
>   declares a floor above 10.9 or links a symbol 10.9 lacks. This is the in-CI equivalence proof — every
>   project needs it (or an equivalent gate), since no 10.9 runner validates the output.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
