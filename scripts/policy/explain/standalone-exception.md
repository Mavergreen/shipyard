# standalone-exception

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-standalone-archive.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### standalone-archive:20 (2798–2800)

Binding: Finding:  standalone-exception: no-standalone scoped short glob or bare reason for inherently meaningless kext/system extension/daemon/SDK/data/preset; conflicting archive fails.

> - **Where a standalone form is meaningless** (a kext, a system extension, a launchd daemon, SDK or data
>   products, presets), declare `- no-standalone[:<short glob>]: <reason>` under `## Conformance
>   deviations`. Declaring it while also publishing an archive for that product fails.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
