# ingredient-settled

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/ingredients-settled.sh`. Tier: remote.

Source obligations (frozen skill at 49620af0):

- `family-conventions-checked-not-just-written-down:52` (lines 3457–3459): **The settled check (coalesced ingredient bumps).** A repo whose ingredients are products of other family repos would otherwise merge a bump of X before the product between them has taken X. A repo that wants the check adds this caller, as 
- `family-conventions-checked-not-just-written-down:53` (lines 3461–3471): ```yaml on: { pull_request: { branches: [main] }, schedule: [{ cron: "17 * * * *" }] } concurrency: group: ingredients-settled-${{ github.event.pull_request.number || github.ref }} cancel-in-progress: ${{ github.event_name == 'pull_request'
- `family-conventions-checked-not-just-written-down:54` (lines 3473–3477): - **The status is `ingredients-settled`**, posted on the PR's head commit. `success`: nothing to wait for (not a Renovate branch, no Mavergreen ingredient changed, every other product between has caught up, or the PR is labelled). `pending`
- `family-conventions-checked-not-just-written-down:55` (lines 3478–3478): - **A PR labelled `urgent` or `security` is settled at once.**
- `family-conventions-checked-not-just-written-down:56` (lines 3479–3480): - **The 24h backstop:** a bump waits at most 24 hours after the newest bumped ingredient was published, then goes through with a warning naming who lagged.
- `family-conventions-checked-not-just-written-down:57` (lines 3481–3485): - **The hourly sweep** (`mode: sweep`) re-judges every open same-repo `renovate/*` PR, since a release elsewhere or a late label changes the answer with no event on the PR. PR mode checks only same-repo PRs, because a fork PR's read-only to
- `family-conventions-checked-not-just-written-down:58` (lines 3486–3486): - **`settle` requires the status** once this caller exists, via `required-checks.sh`.
- `family-conventions-checked-not-just-written-down:59` (lines 3487–3487): - **The caller needs no `required` job**: a workflow whose every job is this call is exempt from the gate.
- `family-conventions-checked-not-just-written-down:60` (lines 3489–3491): `sh "$SHIPYARD_SCRIPTS/family-graph.sh" [--from-dir DIR]` prints the family's ingredient graph (`consumer -> ingredient`, then `DIAMOND` and `CYCLE` lines); it exits 3 when the graph is incomplete (a repo skipped or a name unmapped, listed 

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
