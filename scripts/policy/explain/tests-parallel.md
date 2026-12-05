# tests-parallel

State: implemented by the shared repository test runner. With Perl, the
runner defaults to the CPU count and launches every test in its own process
group with empty stdin. It prints results in file order even when a later test
finishes first. An explicit job count of one or an environment without Perl
runs tests serially. Invalid counts fail before discovery.

Home: `scripts/run-repo-tests.sh`. Tier: operation.
Fixture: `tests/run-repo-tests-test.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### running-a-repo-s-tests:3 (3669–3673)

Binding: Finding:  tests-parallel: one test file per CPU, results file order, stdin /dev/null, own process group; no perl serial fallback, jobs=1 serial, invalid nonpositive/noninteger exit2.

> - **The runner runs test files in parallel, one per CPU, and prints results in file order.** A test
>   file gets stdin from `/dev/null` and runs in its own process group. Parallelism needs `perl` (every
>   macOS and Ubuntu runner has it); without it the runner runs files one at a time, as it used to.
>   `MAVERICKS_TEST_JOBS=1` restores serial runs, for a repo whose tests share a fixed path. Any other
>   value that is not a positive integer is a usage error (exit 2).

The same scheduling code runs from `scripts/policy/run-strict-host-tests.sh`
after the strict host checks select the test files.
