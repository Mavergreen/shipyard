# contract-wording

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/policy/decisions.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-transitional-decision-without-an-exit-task-is-a-permanent-one:8 (3247–3248)

Binding: Finding:  contract-wording: specify library function call when required rather than ambiguous delegation.

> - Corollary for spec wording: prefer "call the library function" over
>   "delegate to existing code". Ambiguity in a plan is executed, not queried.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
