# bats-required

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/run-repo-tests.sh`. Tier: runtime.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### running-a-repo-s-tests:6 (3654–3657)

Binding: Finding:  bats-required: missing bats with .bats tests fails, install action provisions it; never skip.

> - **`bats` is required, not optional.** `install@v1` installs it on any runner that lacks it, so a
>   `.bats` file with no bats means a broken environment — `run-repo-tests.sh` reports **FAIL**, not
>   SKIP. A skipped assertion is one nobody is checking, which is the hole that let two tests rot.
>   Working locally without bats: `brew install bats-core` (or your platform's package).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
