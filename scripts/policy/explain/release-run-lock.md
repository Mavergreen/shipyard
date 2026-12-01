# release-run-lock

State: planned migration; this entry does not claim portable enforcement.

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
