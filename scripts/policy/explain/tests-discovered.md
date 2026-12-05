# tests-discovered

State: implemented as a checkout check in `scripts/policy/rules/test-discovery.sh`.

The check binds tracked top-level shell suites to the shared test runner and
verifies the command's checkout and Shipyard source. For a CTest product
without top-level shell suites, a complete CTest command also qualifies.
The check follows required local reusable jobs from applicable workflow
entries. Conditional routes, unverified wrapper forwarding, and unresolved
CTest preset filters block proof. Workflow prose and individually selected
tests establish no discovery route.

Use `sh scripts/policy/workflow/model.sh test-discovery --workflow PATH`
to see the direct whole-suite commands in one file.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:8 (3393–3393)

Binding: Finding:  tests-discovered: check2 test files imply workflow executes them on noncomment line.

> | **2.** Test files exist ⇒ some workflow runs them, on a non-comment line | Nine unrun tests, two silently rotted, is what "we'll wire it up later" looks like — a commented-out `run-repo-tests.sh` line must not read as wired |

### running-a-repo-s-tests:2 (3665–3668)

Binding: Finding:  tests-discovered: shared runner discovers every top-level tests/*.sh and *.bats or ctest driver; nested dirs fixtures/subsuite entrypoints.

> - **Use the shared runner: `sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh" [ctest-preset]`.** It runs every
>   top-level `tests/*.sh` and `tests/*.bats` — or `ctest` where that is the driver — so a newly added
>   test file runs the day it lands. Subdirectories are fixtures and sub-suites with their own entry
>   points, not tests to run.

### running-a-repo-s-tests:10 (3722–3725)

Binding: Finding:  tests-discovered: never hand-enumerate test files in CI; discovery catches new and stale tests.

> - **Never hand-enumerate test files in CI.** That is how `macports-legacy-support` ended up with nine
>   test files it had not run since each was written — two of which had rotted: one asserting Renovate's
>   pre-migration `fileMatch` key, one checking an `.icns` filename that changed when the repo was
>   renamed. Neither was a product bug; both were invisible because nothing ran them.

### new-project-checklist:10 (3850–3853)

Binding: Finding:  conventions-wired/tests-discovered/notes-generator-only: run family gate and shared suite in CI, gate checks listed constraints including generator body.

> 9. Call `check-family-conventions.sh` in CI, and run the suite with `run-repo-tests.sh`. The gate fails
>    on: no `concurrency:`; test files nothing runs; no `INGREDIENTS.md`; a Renovate key the preset
>    already sets; a release that publishes no notes body; a release body not built by `release-notes.sh`
>    (check 14 — `--generate-notes` no longer passes).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
