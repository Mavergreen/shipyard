# patches-applied-once

State: implemented at preparation. The shared patch operation hashes the frozen patch set before applying it. The prepared-source checker independently compares the ordered receipt to the manifest.

Contract: Apply PATCHDIR/*.patch in name order without fuzz, record their SHA-256 set in the source receipt, no-op for the same set, and refuse a source tree patched with a different set.

Intended home: `scripts/apply_patches.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:31 (236–236)

Binding: Apply sorted patches without fuzz once per recorded SHA set; same-set no-op and changed-set refusal belong to the shared operation.

> | `apply_patches.sh SRC PATCHDIR` | applies `PATCHDIR/*.patch` to an unpacked source once, in name order with no fuzz; records their SHA-256s in `SRC/.mavergreen-patches`, no-ops on the same set, refuses a tree patched with another | a hand-rolled `patch` loop |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
