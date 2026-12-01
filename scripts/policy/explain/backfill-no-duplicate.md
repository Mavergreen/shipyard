# backfill-no-duplicate

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/policy/decisions.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:7 (557–558)

Binding: Finding:  backfill-no-duplicate: MacPorts and family source must never define same symbol; delete family copy when upstream gains it.

>    - **Rule 2:** MacPorts and our code never define the same symbol (the link fails). When MacPorts gains
>      a symbol we carry, ours is deleted.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
