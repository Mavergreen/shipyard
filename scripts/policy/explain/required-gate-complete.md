# required-gate-complete

State: implemented at the required-check discovery entry point. A tracked
pull-request aggregate must name every other job exactly once, run through
failed dependencies, and pass the current `toJSON(needs)` to the registered
shared gate in a step that can fail the job. Same-tree local gate use binds
the registered producer bytes. An all-conventions workflow retains its own
check context. A workflow whose jobs all call the shared
`ingredients-settled.yml` uses the `ingredients-settled` context without a
separate `required` aggregate job. A pull request workflow with additional
non-settlement jobs still needs its aggregate.

Required-check discovery reports authored context names. Repository
settlement applies branch protection using those names.

The aggregate job below assumes that `build` and `test` are the other
jobs in `.github/workflows/ci.yml`. Use the actual job IDs for this workflow.

```yaml
  required:
    name: required (ci)
    if: always()
    needs: [build, test]
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/shipyard/.github/actions/required-gate@v1
        with: { needs: "${{ toJSON(needs) }}" }
```

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### smoke-only-in-a-publishing-run:3 (1305–1314)

Binding: Finding: EXAMPLE YAML canonical smoke-only-in-a-publishing-run:2; shared publish term and publish needs smoke, acceptance and scan; names/runner are illustrative.

> ```yaml
>   modern-smoke:
>     needs: [ver, build]
>     if: needs.ver.outputs.publish == 'yes'
>     runs-on: macos-26
>   publish:
>     needs: [ver, build, modern-smoke, <10.9 acceptance>, scan]
>     if: needs.ver.outputs.publish == 'yes'
>     uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
> ```

### family-conventions-checked-not-just-written-down:48 (3458–3460)

Binding: The native required-check discovery validates authored aggregate jobs and lists the protected context names. Conventions-only and settlement-only workflows use their own contexts. Applying branch protection remains a repository settlement step.

> **The required gate (checks 30-34, not landed yet; adopted per repo).** Branch protection requires one check
> per PR-triggered workflow, `required (<stem>)`, so a job added later is covered without touching the
> protection. Each such workflow ends in this job, which lists every other job in its `needs:`:

### family-conventions-checked-not-just-written-down:50 (3473–3478)

Binding: Finding:  required-gate-complete/required-skip-policy/publish-retry-scoped: needed failure/cancel fails, skipped passes, empty needs exit2; required-checks derives protection; failed publish retry dispatch only main, tag taken, not reconcile.

> It fails when a needed job failed or was cancelled; skipped passes. `needs` is the action's only input,
> and an empty one is a misconfiguration (exit 2). `required-checks.sh [DIR]` prints what a repo's
> protection must require, read from its workflows, and `setup-family-repo.sh settle` uses it. A
> release workflow's `publish` job gets a caller of `retry-release.yml`, which re-dispatches the release,
> gated, when publish lost its tag to another run (`retry-decision.sh` decides: on `main`, not already a
> reconcile run, tag taken):

### family-conventions-checked-not-just-written-down:59 (3519–3519)

Binding: Finding:  required-gate-complete: workflow whose every job is settled reusable call needs no required aggregate job.

> - **The caller needs no `required` job**: a workflow whose every job is this call is exempt from the gate.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
