# test-version-not-literal

State: implemented for tracked shell product version assertions.

The ordinary family gate runs the same source check for a tracked root
`UPSTREAM_VERSION`, using local or CI checkout bytes and identifying the
file and line of rejected assertions.

The checkout check follows the registered product's actual `--version` argv
into shell equality and case assertions, including simple captures and
first-line filters. A hardcoded expected version fails even when assigned
through a variable. The expected version must come from the tracked root
`UPSTREAM_VERSION` or a supported tracked build version helper. Ambiguous
expectations block the check. Comments and distinct mock executables do not establish a product assertion.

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

Run `shipyard-check --root .` for the tracked test verdicts.
