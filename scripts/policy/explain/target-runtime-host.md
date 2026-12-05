# target-runtime-host

State: implemented for declared Intel release programs and native runtime receipts.

For a tracked release with a single Intel Mavericks test target, planning on
another host keeps its portable observations and defers execution of the
shipped Intel program. Runtime verification requires a source- and
artifact-bound receipt from Darwin 13 with OS X 10.9 and native Intel process
and hardware identities. The receipt binds the declared raw release programs.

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
