# target-version

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/test-evidence.sh`. Tier: runtime.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### acceptance-on-real-10-9:7 (2528–2529)

Binding: Finding:  target-version: smoke asserts installed manifest equals version just installed to catch stale install.

> - the smoke is keyed to the version the job installed: it asserts the installed manifest's version
>   equals it, so a 10.9 box with an older install fails for the right reason;

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
