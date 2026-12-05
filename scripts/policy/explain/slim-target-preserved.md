# slim-target-preserved

State: implemented in the installed helper. Slimming selects files by
component-wise host path patterns from the installed manifest. Products
with target libraries outside those patterns retain their library bytes
when their host programs are slimmed.

Implementation: `scripts/mavergreen.sh`. Tier: installed helper operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-toolchain-one-product-default-target-10-9-x86-64:11 (351–352)

Binding: Finding:  slim-target-preserved: never slim target libraries including dual-use host/target; declare programs only.

> - **Target libraries are never slimmed**, including a library both host programs load and output
>   links against (openssl's `lib/*.dylib`): such a product declares only its programs.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
