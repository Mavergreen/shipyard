# settled-backstop

State: implemented through the shared ingredient status operation.

The shared decision measures the latest publication time among all bumped ingredients, using their exact published tags. An unresolved dependency warns and settles at or after twenty-four hours. A draft, different tag, or unavailable publication date blocks the decision.

Existing or intended home: `scripts/ingredients-settled.sh`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:56 (3511–3512)

Binding: Finding:  settled-backstop: after 24h since newest bumped ingredient release proceed with warning naming laggards.

> - **The 24h backstop:** a bump waits at most 24 hours after the newest bumped ingredient was published,
>   then goes through with a warning naming who lagged.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
