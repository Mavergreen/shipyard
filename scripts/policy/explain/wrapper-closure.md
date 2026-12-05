# wrapper-closure

State: implemented as a checkout check in `scripts/policy/rules/wrapper-closure.sh`.

The checkout check reads actual copy commands in tracked shell tests.
When the source is the checkout's build wrappers and the destination is
a fixture build directory, copy the entire build directory or expand
`build/*.sh`. A quoted glob and a list of today's individual wrappers
both fail. Recursive paths whose destination may nest the build directory
report blocked so the fixture can name the directory contents explicitly.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### version-scaffolding-shared-wrapped:7 (1503–1504)

Binding: Finding: wrapper-closure: tests copying build into temporary tree include every build/*.sh, not handpicked subset.

> - If a repo's test copies `build/` into a temp dir, copy **all** of `build/*.sh`. Cherry-picking a
>   named subset silently breaks a wrapper that sources `msc.sh` — it caught two repos.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
