# ingredient-settled

State: implemented through the shared ingredient status operation.

The shared status decision evaluates declared ingredients of a Renovate PR against published dependencies. For a PR evaluated by the shared workflow, either exact GitHub label `urgent` or `security` settles the ingredient check immediately. The workflow filters exact label names in both PR and sweep mode, then sends the decision to the relevant head SHA. Unreadable evidence required for the decision produces a failure.

Existing or intended home: `scripts/ingredients-settled.sh`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:52 (3489–3491)

Binding: Finding:  ingredient-settled: optional caller for coalescing downstream bumps; not an unconditional requirement for every repo.

> **The settled check (coalesced ingredient bumps).** A repo whose ingredients are products of other
> family repos would otherwise merge a bump of X before the product between them has taken X. A repo
> that wants the check adds this caller, as `.github/workflows/ingredients-settled.yml`:

### family-conventions-checked-not-just-written-down:54 (3505–3509)

Binding: Finding:  ingredient-settled: head status success for non-Renovate/no family input/all caught up/label, pending names lag and duration, failure on unreadable state or job failure; never silent pass.

> - **The status is `ingredients-settled`**, posted on the PR's head commit. `success`: nothing to wait
>   for (not a Renovate branch, no Mavergreen ingredient changed, every other product between has caught
>   up, or the PR is labelled). `pending`: waiting, and the description says on whom and for how long.
>   `failure`: it could not tell (a registry or Declared state it cannot read, or the job itself could not
>   run). Never a silent pass.

### family-conventions-checked-not-just-written-down:55 (3510–3510)

Binding: Finding:  ingredient-settled: urgent or security label immediately settles PR.

> - **A PR labelled `urgent` or `security` is settled at once.**

### family-conventions-checked-not-just-written-down:57 (3513–3517)

Binding: Finding:  ingredient-settled: hourly base-repo sweep rechecks same-repo Renovate and posts success for other open PRs including forks; PR mode only same-repo because fork cannot post.

> - **The hourly sweep** (`mode: sweep`) re-judges every open same-repo `renovate/*` PR, since a release
>   elsewhere or a late label changes the answer with no event on the PR. PR mode checks only same-repo
>   PRs, because a fork PR's read-only token cannot post a status. The sweep runs in the base repo with
>   write permission, so it also posts `success`, "not a Renovate PR; not checked", on the head of every
>   other open PR, forks included. Once the status is required, a fork PR's arrives within the hour.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
