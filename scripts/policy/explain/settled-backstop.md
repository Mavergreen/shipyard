# settled-backstop

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/ingredients-settled.sh`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:56 (3479–3480)

Binding: Finding:  settled-backstop: after 24h since newest bumped ingredient release proceed with warning naming laggards.

> - **The 24h backstop:** a bump waits at most 24 hours after the newest bumped ingredient was published,
>   then goes through with a warning naming who lagged.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
