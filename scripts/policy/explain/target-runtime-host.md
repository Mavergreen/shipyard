# target-runtime-host

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/lib/host-arch.sh`. Tier: runtime.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### rosetta-none-ci-included-x86-64-runs-on-10-9:3 (2472–2475)

Binding: Finding:  target-runtime-host: shipped x86 tests execute installed product in 10.9 guest; modern host runs static half and skips executing half 77.

> **A test of the shipped x86_64 product belongs in the acceptance job.** Whatever a test asserts by
> executing the product (it starts, its defaults, what its own tools read), assert it in the guest,
> against the INSTALLED product, in the script the acceptance job runs. The same test on a modern host
> runs its static half and SKIPs (77) the half that executes.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
