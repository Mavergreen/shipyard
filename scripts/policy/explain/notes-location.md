# notes-location

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/lifecycle-preflight.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:31 (1772–1774)

Binding: Finding: notes-location/notes-generator-only: limits/install/usage belong in README, retired human-edit marker neither required nor written and body containing it refused.

>   Known limits, install steps and usage belong in the repo's README, not in a release. The human-edit
>   mark `<!-- edited by a human -->` is retired: `release-notes.sh` neither requires nor writes it, and
>   `check-release-notes.sh` still refuses a body that carries it.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
