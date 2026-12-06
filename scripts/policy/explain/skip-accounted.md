# skip-accounted

State: implemented by the strict host test runner.

Runner: `scripts/policy/run-strict-host-tests.sh`. Tier: operation.

Run `sh scripts/policy/run-strict-host-tests.sh --root ROOT` or run
`sh scripts/run-repo-tests.sh --strict-host` from the checkout. Strict
mode reports declared macOS-only tests on other hosts and fails any
host-agnostic suite that reports a skip by exit 77 or TAP. It requires
at least one host-agnostic suite to run, including when `tests/` is absent.
Ordinary runs retain their normal exit 77 skip reporting. A suite can exit
successfully after an internal branch omits cases without producing a TAP
skip or status 77. The runner's result covers reported skips. Evidence for
such an omission comes from the test itself.

Evidence: `tests/run-repo-tests-test.sh` exercises both entrypoints and
the missing directory, declared platform, skip and empty-coverage cases.
`tests/test-evidence-analyzer-test.sh` exercises TAP and unavailable
analysis.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:75 (3593–3594)

Binding: Finding:  skip-accounted: strict-host cannot detect partial internal skip without exit77 or bats skip, report limitation rather than full coverage.

> - **`--strict-host` cannot see a host-agnostic suite that skips PART of itself internally** without
>   exiting 77 or using bats' `# skip`.

### running-a-repo-s-tests:4 (3674–3678)

Binding: Finding:  skip-accounted: genuinely unavailable artifact/host test exits77, not arbitrary CI choice; x86 execution skip on arm64 by CPU and acceptance on 10.9.

> - **A test that cannot run yet exits 77 to SKIP**, the same idiom as ctest's `SKIP_RETURN_CODE 77`.
>   Guard on the artifact you need (`[ -d "$OUT" ] || { echo "not built — skipping"; exit 77; }`) rather
>   than failing a CI run that was never going to have it. **"Cannot run" is a fact about the host, never
>   a choice CI makes:** a test that executes x86_64 binaries SKIPs that half on any arm64 host,
>   decided from the CPU and never by trying (see "Rosetta", above), and the acceptance job runs it on 10.9.

### running-a-repo-s-tests:5 (3679–3685)

Binding: Finding:  host-tools-declared/skip-accounted: macOS-only header skips off host; strict-host all declared, host-agnostic skip fails and at least one runs, incompatible ctest preset.

> - **A test declares where it can run** (check 22's header line). One declared `# platform: macOS-only --
>   <why>` is not run off macOS: the runner prints `SKIP <file> (macOS-only)` instead.
>   `run-repo-tests.sh --strict-host` is for a job whose purpose is proving the host-agnostic half works
>   on its host, as shipyard's Linux job does. Under it, every test must declare. A host-agnostic test
>   that skips, whether by exit 77 or a bats `# skip`, **fails**, because "needs a Mac" is already
>   declared and any other skip means broken. A run that ran no host-agnostic test fails too. It cannot be
>   combined with a ctest preset.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
