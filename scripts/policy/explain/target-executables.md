# target-executables

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/test-evidence.sh`. Tier: runtime.

Both commands in the published Recaulk `20261201.1` product `bin/` were
exercised on Mavericks 10.9.5 from an extracted package. `recaulk-config`
passed the tagged relocation suite, which uses its flags to compile, link,
and run test programs. `recaulk-materialize` emitted the shipped version and
created a `swift-foundation` SDK view from the pinned 10.9 SDK in scratch.
This covers those two commands. Installer hooks and other shipped executables
require separate runs.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### acceptance-on-real-10-9:6 (2527–2527)

Binding: Finding:  target-executables: execute every shipped executable at least version or equivalent.

> - every executable the pkg ships runs, at least `--version` or an equivalent;

### acceptance-on-real-10-9:10 (2535–2536)

Binding: Finding:  target-required/target-no-skip: openssh example downloads own artifact, installs, runs guest smoke failing 77, publish needs guest. Canonical acceptance-on-real-10-9:3–:8, example only.

> openssh's `on-mavericks` is the model: download the dist artifact, install the pkg, run
> `tests/smoke-mavericks.sh` in the guest, fail on 77, and publish needs it.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
