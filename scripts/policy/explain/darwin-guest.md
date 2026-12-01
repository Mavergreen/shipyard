# darwin-guest

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/policy/workflow/model.sh`. Tier: workflow.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:5 (1122–1124)

Binding: Finding:  darwin-guest: tests needing Darwin but not modern macOS run 10.9 VM guest on Linux, not macOS runner.

> **A test that needs a Darwin kernel or userland, but not modern macOS, runs in a mavericks-vm 10.9
> guest on Linux** (see "Acceptance on real 10.9"), not on a macOS runner: `flock`, process groups,
> `sun_path`, bash 3.2 and BSD tools are all 10.9's too.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
