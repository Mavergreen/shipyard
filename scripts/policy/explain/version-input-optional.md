# version-input-optional

State: planned; no executable enforcement is claimed.

Contract: Builds derive or receive their version without assuming a pre-existing VERSION file; VERSION is generated, ignored and never committed.

Intended home: `scripts/release-version.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### common-mistakes:8 (3992–3992)

Binding: VERSION is untracked/generated and a build must not assume it already exists.

> - Committing `VERSION`, or building assuming it exists → it's gitignored/workflow-written.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
