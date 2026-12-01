# legacy-gate-coverage

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### executable-convention-discovery:2 (4003–4008)

Binding: Discover the implemented checkout slice and its limits; retain existing gates until their replacements are implemented and adopted.

> `shipyard-check --root .` (source: `sh scripts/policy-check.sh --root .`) exposes
> the executable checkout slice. `--list` reports implemented and deferred contracts;
> `--explain RULE` gives rationale. README's Executable conventions entry documents
> inputs, compatibility decisions and original-input staging. Keep the existing
> gates until their replacements are implemented and adopted; the inventory alone
> does not enforce a contract.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
