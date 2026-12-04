# workflow-no-inflight-change

State: implemented for source-bound lifecycle preflight. A main push that changes workflow files needs a complete run sample. Any active run whose publishing role is unknown blocks the update. The result describes the observation time.

Existing or intended home: `scripts/cut-release.sh`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### cutting-a-release:4 (3743–3747)

Binding: Finding:  workflow-no-inflight-change: do not update main workflow while publishing run in flight, await completion or redispatch main after resulting 403.

> **Don't change workflow files on main while a publishing release run is in flight.** A run's token
> can't create a tag on the older commit it built once main's workflows have changed under it: rust's
> 1.99.1-mavericks.3 publish failed with a 403 because a PR that changed workflow files merged during the
> run (2026-10-18). Let the release finish first; if it already failed that way, dispatch it again
> from main (`cut-release.sh`), as publish-release's error says.

### common-mistakes:10 (3994–3998)

Binding: Do not push product workflow changes during an in-flight release; dispatch from new main when that mismatch has caused a failed publish.

> - Pushing a workflow change to a product while one of its release runs is in flight → that run's
>   publish fails `403 Resource not accessible by integration` creating the release. `GITHUB_TOKEN`
>   may not create a tag on a commit whose `.github/workflows/` differ from the default branch's, and
>   your push just made them differ. Nothing is published and no tag is left; re-dispatch from the new
>   `main`. (openssh 9.9p2-mavericks.4, 2026-09-11: re-running the failed job fails the same way.)

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
