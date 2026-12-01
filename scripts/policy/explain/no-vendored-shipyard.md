# no-vendored-shipyard

State: planned; no executable enforcement is claimed.

Contract: Consume shipyard through its installed action; do not vendor its source or SHA-pin the install action. Use moving @v1 normally and an explicitly justified immutable release when necessary.

Intended home: `scripts/policy/workflow/model.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### common-mistakes:11 (3938–3938)

Binding: Use installed @v1 normally rather than vendoring shipyard or SHA-pinning the action.

> - Vendoring shipyard or pinning its action to a SHA → consume `@v1` via the install action.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
