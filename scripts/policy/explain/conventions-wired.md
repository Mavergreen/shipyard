# conventions-wired

State: implemented for identified family product checkouts. Tier: checkout.

`shipyard-check` verifies that a tracked workflow covering pull requests to
`main` invokes the shared `family-conventions.yml` gate in a job that runs and
fails normally. The shared gate accepts `v1` and full v1 release references.
For Shipyard itself, the check also follows the tracked local workflow and
requires the gate to run after checkout of the candidate source. A tracked
`release.yml` gives the gate source to inspect. The native workflow reader
checks the trigger separately from the gate job so a path filter or an opaque
job condition cannot supply a passing verdict.

Shipyard is identified by its tracked CMake package configuration. Consumer
checkouts are identified by their literal Mavergreen GitHub origin and their
tracked product release workflow.

The reusable job checks out Shipyard into `.shipyard` and runs
`sh .shipyard/scripts/check-family-conventions.sh` from the caller checkout.
This entry point can run without Shipyard's CMake modules installed.

A dedicated product convention workflow can use this tracked caller.

```yaml
on:
  pull_request:
    branches: [main]
jobs:
  conventions:
    uses: Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1
```

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:8 (123–127)

Binding: Make PyYAML importable in the existing job Python only when missing, without interpreter swap. Consumers neither provision it themselves nor skip the release conventions gate.

>   On every runner it also makes **PyYAML** importable for the job's own `python3` (`pip --user`,
>   only when missing; it never swaps in another interpreter). The conventions gate needs it to parse
>   workflows, and a product repo's suite runs that gate in its release job. So a repo neither
>   provisions PyYAML itself nor skips the gate for want of it: both were tried (drydock and pi
>   provisioned their own, fd and rg skipped), and a skipped gate checks nothing.

### family-conventions-checked-not-just-written-down:2 (3369–3372)

Binding: Finding:  conventions-wired: shared family checker runs in every product CI and fails violations.

> `sh "$SHIPYARD_SCRIPTS/check-family-conventions.sh"` runs in every product repo's CI and **fails the build**
> on any of these. It exists because seven repos started from one shape and drifted into two publishers,
> four concurrency policies, three repos not running their own tests, and 11 copies of one incantation —
> none of which anything detected. A convention that is not checked is a convention that drifts.

### family-conventions-checked-not-just-written-down:89 (3648–3648)

Binding: Finding:  conventions-wired: call reusable family-conventions workflow rather than duplicating check wiring.

> Wire it with the reusable workflow — three lines, and it never changes when a check is added:

### family-conventions-checked-not-just-written-down:91 (3656–3658)

The historical Swift example below describes an
older release shape. The Swift release workflow at `6239a113` installs
Shipyard and publishes packages. Its PR conventions workflow uses the
reusable source gate.

Binding: Finding:  conventions-wired: reusable workflow checks out shipyard itself and works for repos not installing shipyard CMake.

> It checks out shipyard itself rather than expecting `$SHIPYARD_SCRIPTS`, so it also gates repos that do
> not consume shipyard's CMake side at all (swift-toolchain builds and mirrors — no install step, no
> updater, no `.pkg`). A gate only some repos can run is not a family convention.

### new-project-checklist:10 (3850–3853)

Binding: Finding:  conventions-wired/tests-discovered/notes-generator-only: run family gate and shared suite in CI, gate checks listed constraints including generator body.

> 9. Call `check-family-conventions.sh` in CI, and run the suite with `run-repo-tests.sh`. The gate fails
>    on: no `concurrency:`; test files nothing runs; no `INGREDIENTS.md`; a Renovate key the preset
>    already sets; a release that publishes no notes body; a release body not built by `release-notes.sh`
>    (check 14 — `--generate-notes` no longer passes).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
