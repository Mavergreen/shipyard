# bats-required

State: implemented in planning, shared-runner execution and runtime evidence verification.

A selected Bats suite requires Bats. The plan blocks when Bats is missing and
the runner requires the executed suite to account for every TAP case.
An absent or incomplete TAP stream cannot satisfy a required observation.
`shipyard-check --runtime` reports this verdict from the verified runner logs.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### running-a-repo-s-tests:6 (3686–3689)

Binding: Finding:  bats-required: missing bats with .bats tests fails, install action provisions it; never skip.

> - **`bats` is required, not optional.** `install@v1` installs it on any runner that lacks it, so a
>   `.bats` file with no bats means a broken environment — `run-repo-tests.sh` reports **FAIL**, not
>   SKIP. A skipped assertion is one nobody is checking, which is the hole that let two tests rot.
>   Working locally without bats: `brew install bats-core` (or your platform's package).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
