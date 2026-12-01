# publish-retry-scoped

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/required-gate.sh`. Tier: workflow.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:50 (3473–3478)

Binding: Finding:  required-gate-complete/required-skip-policy/publish-retry-scoped: needed failure/cancel fails, skipped passes, empty needs exit2; required-checks derives protection; failed publish retry dispatch only main, tag taken, not reconcile.

> It fails when a needed job failed or was cancelled; skipped passes. `needs` is the action's only input,
> and an empty one is a misconfiguration (exit 2). `required-checks.sh [DIR]` prints what a repo's
> protection must require, read from its workflows, and `setup-family-repo.sh settle` uses it. A
> release workflow's `publish` job gets a caller of `retry-release.yml`, which re-dispatches the release,
> gated, when publish lost its tag to another run (`retry-decision.sh` decides: on `main`, not already a
> reconcile run, tag taken):

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
