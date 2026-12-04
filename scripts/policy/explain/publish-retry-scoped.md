# publish-retry-scoped

State: implemented for the shared retry workflow and an inspected consumer caller.

Runner: `scripts/policy/workflow/retry-release.sh`. Tier: workflow.

The caller must select retry only after its own publication fails and must
pass the same attempted version. The reusable workflow waits for the
decision helper to confirm an exact existing tag on main in a non-reconcile
run. It dispatches the same release workflow on main with `reconcile=true`
and the caller's scoped token. Unreadable or malformed tag observations never
authorize a dispatch.

```sh
sh scripts/policy/workflow/retry-release.sh --caller PATH_TO_RELEASE_YAML \
  --workflow .github/workflows/retry-release.yml --out /tmp/publish-retry.tsv
```

Use `--entry WORKFLOW_FILE` for a release workflow with a different filename.
Evidence: `tests/policy-publish-retry-scoped-test.sh` checks the reusable
workflow and caller mutations and uses a temporary Git repository for exact
tag lookup. `tests/retry-decision.bats` exercises branch, reconcile and
remote observation refusals.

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
