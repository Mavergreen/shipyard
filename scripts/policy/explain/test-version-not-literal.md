# test-version-not-literal

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/release-version.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:30 (904–905)

Binding: Finding:  test-version-not-literal: tests read upstream version from UPSTREAM_VERSION, never literal.

> - **A test that encodes the upstream version MUST read it from `UPSTREAM_VERSION`, never hardcode** — a
>   hardcoded version fails its own CI on the next Renovate bump and blocks the automerge.

### common-mistakes:3 (3984–3984)

Binding: Tests must not hard-code an upstream version.

> - Hardcoding the upstream version in a test → self-blocks the next Renovate automerge.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
