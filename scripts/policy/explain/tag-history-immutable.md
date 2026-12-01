# tag-history-immutable

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/release-version.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:13 (823–825)

Binding: Finding:  tag-history-immutable: do not rewrite mislabeled published release or backfill notes; derive next version, revisit on broken consumer pin.

> - A mislabeled published release is accepted as-is; the next version is whatever the deriver prints
>   (container-tools continues at 20261025.20). No recovery rewrites history; no notes are back-filled.
>   Revisit if a mislabel breaks a consumer's pin.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
