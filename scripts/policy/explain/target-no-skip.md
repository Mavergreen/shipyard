# target-no-skip

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/test-evidence.sh`. Tier: runtime.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### acceptance-on-real-10-9:8 (2530–2530)

Binding: Finding:  target-no-skip: guest smoke and guest tests fail exit77; ordinary run-repo-tests retains skip semantics.

> - the job's own smoke and guest tests fail on 77; `run-repo-tests.sh` keeps treating 77 as a skip;

### acceptance-on-real-10-9:10 (2535–2536)

Binding: Finding:  target-required/target-no-skip: openssh example downloads own artifact, installs, runs guest smoke failing 77, publish needs guest. Canonical acceptance-on-real-10-9:3–:8, example only.

> openssh's `on-mavericks` is the model: download the dist artifact, install the pkg, run
> `tests/smoke-mavericks.sh` in the guest, fail on 77, and publish needs it.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
