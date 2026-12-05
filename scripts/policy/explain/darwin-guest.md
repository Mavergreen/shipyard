# darwin-guest

State: implemented for explicit `run-repo-tests.sh --required-guest` suites
in an authored workflow.

The reusable family conventions workflow's `linux-preflight` input runs the
same guest placement check as `sh scripts/check-linux-preflight.sh`. A declared
guest suite must name a regular tracked test and run in a Mavericks VM action
body or in a matching guest shell prepared by that action on Ubuntu. Cached
preparation and tolerated failures cannot satisfy the required route.

The `macOS-only` header describes a host requirement. Selecting a test for
Mavericks execution remains an authored decision that the guest runner's
explicit arguments record. Test execution evidence is checked separately.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:5 (1122–1124)

Binding: Finding:  darwin-guest: tests needing Darwin but not modern macOS run 10.9 VM guest on Linux, not macOS runner.

> **A test that needs a Darwin kernel or userland, but not modern macOS, runs in a mavericks-vm 10.9
> guest on Linux** (see "Acceptance on real 10.9"), not on a macOS runner: `flock`, process groups,
> `sun_path`, bash 3.2 and BSD tools are all 10.9's too.

See `tests/policy-darwin-guest-test.sh` and `tests/policy-linux-preflight-test.sh`
for route and shared entry-point fixtures.
