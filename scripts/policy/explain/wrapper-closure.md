# wrapper-closure

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/templates/msc.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### version-scaffolding-shared-wrapped:7 (1488–1489)

Binding: Finding: wrapper-closure: tests copying build into temporary tree include every build/*.sh, not handpicked subset.

> - If a repo's test copies `build/` into a temp dir, copy **all** of `build/*.sh`. Cherry-picking a
>   named subset silently breaks a wrapper that sources `msc.sh` — it caught two repos.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
