# compat-symbols

State: implemented for the complete supported native program set of a planned final distribution.

Use `shipyard-check --root ROOT --dist DIST --release-context CONTEXT`
or the equivalent `scripts/policy-check.sh` from a Shipyard checkout.
The artifact gate requires fresh source and artifact identity, strict native
compatibility with bound references, and coverage of the full discovered
program set. It reports failure when a program imports a known unavailable
Mavericks symbol and reports blocked when the required measurements cannot
be collected. The guard retains its scoped weak-import rules and reads all
relevant slices without running any supplied program.

The public gate fixture rejects hard `_clock_gettime` and `_getattrlistbulk`
imports in binaries whose floor and SDK both say 10.9. Mavericks 10.9.5
exports `getattrlist` and its native symbol lookup for `getattrlistbulk`
fails. Apple introduced `getattrlistbulk` in OS X 10.10.
[Apple's XNU manual](https://github.com/apple/darwin-xnu/blob/main/bsd/man/man2/getattrlistbulk.2)
A complete inventory of every possible dynamic symbol/provider and consumers
that do not call the guard are still outside this result.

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
