# tests-parallel

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/run-repo-tests.sh`. Tier: runtime.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### running-a-repo-s-tests:3 (3637–3641)

Binding: Finding:  tests-parallel: one test file per CPU, results file order, stdin /dev/null, own process group; no perl serial fallback, jobs=1 serial, invalid nonpositive/noninteger exit2.

> - **The runner runs test files in parallel, one per CPU, and prints results in file order.** A test
>   file gets stdin from `/dev/null` and runs in its own process group. Parallelism needs `perl` (every
>   macOS and Ubuntu runner has it); without it the runner runs files one at a time, as it used to.
>   `MAVERICKS_TEST_JOBS=1` restores serial runs, for a repo whose tests share a fixed path. Any other
>   value that is not a positive integer is a usage error (exit 2).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
