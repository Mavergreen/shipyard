# cut-release-shared

State: implemented at the shared release dispatch command.

The command reads the selected ref's workflow through the native parser and checks its active run queue before dispatch. The GitHub dispatch receipt supplies the exact run to watch. A successful publish report requires one newly observed release pointing at the submitted run's commit. Run failures report failed jobs. A successful `--if-needed` run may finish without a new release.

Pass `--preflight ROOT PROPOSAL OBSERVED` to evaluate a release proposal
against a clean checkout before dispatch. The proposal and current GitHub
repository ID and branch commit must agree. The helper reads the workflow at
that commit and checks the submitted run's commit even when no release is
published. GitHub dispatch accepts a branch name. If the branch changes
during dispatch, the returned run identifies the mismatch.

Existing or intended home: `scripts/cut-release.sh`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### cutting-a-release:2 (3729–3735)

Binding: Finding:  cut-release-shared/release-run-lock: helper refuses queued/running release same ref, chooses workflow input true or plain, main/default ref override, waits and reports tag URL, failure names jobs or missing publish; --if-needed lets repo decide.

> **`sh scripts/cut-release.sh REPO`** cuts a release of `Mavergreen/REPO`, by a human or an agent alike.
> It refuses while a run of the repo's `release.yml` is queued or running on the ref; dispatches
> `release.yml` on `main` (`--ref` for another), passing whichever publish-anyway input that workflow
> declares (`local_release`, `repackage` or `release`) as `true`, or dispatching plainly where it
> declares none; watches the run to its end; and prints the tag and URL it published. It fails when
> the run fails, naming the failed jobs, and when a requested publish published nothing. `--if-needed`
> dispatches plainly and lets the repo's own logic decide whether anything needs publishing.

### cutting-a-release:3 (3737–3741)

Binding: Finding:  cut-release-shared: use helper rather than manual dispatch due varying inputs/ref preservation; future force_publish plus reason is planned, not current.

> Use it rather than `gh workflow run` by hand: the repos' dispatch inputs differ today (six shapes
> across eleven repos on 2026-10-18), so the right `-f` is per repo, and a re-run of a failed release
> loses the ref shipyard's install action reads, so fix and cut again instead. The flag day (P6)
> replaces those inputs with one, `force_publish` with a required reason, enforced by the gate;
> `cut-release.sh` then takes the reason.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
