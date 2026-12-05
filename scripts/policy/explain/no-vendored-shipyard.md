# no-vendored-shipyard

State: implemented as a checkout check in `scripts/policy/rules/consumer-discovery.sh`.

The native checker rejects a tracked copy of the Shipyard package config or a
Shipyard submodule in a product consumer. It accepts the root config in its own
source checkout. Workflow and composite action `uses` entries must take the
shared installer from `@v1` or an exact v1 release tag. A raw commit or branch
cannot select the released toolchain through that installer. Exact release
availability is checked by the installer.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### common-mistakes:11 (3999–3999)

Binding: Use installed @v1 normally rather than vendoring shipyard or SHA-pinning the action.

> - Vendoring shipyard or pinning its action to a SHA → consume `@v1` via the install action.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
