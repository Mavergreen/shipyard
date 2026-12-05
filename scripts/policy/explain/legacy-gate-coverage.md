# legacy-gate-coverage

State: implemented by the checkout policy for Shipyard source.

`shipyard-check --root .` checks that the default reusable workflow retains a
required call to the shared `check-family-conventions.sh` and that Shipyard's
release requires both checkout gates and the strict Linux suite on the same
source commit. It verifies all nine original top-level family gate regression
suites are tracked and declare host-agnostic execution through the shared runner.

The legacy checker remains active. A passing result certifies the retained
checkout wiring and suite entry points. Retiring an individual check requires
separate evidence of its replacement and adoption.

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

See `tests/policy-self-policy-test.sh` for positive and negative checkout fixtures.
