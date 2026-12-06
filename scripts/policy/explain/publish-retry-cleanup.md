# publish-retry-cleanup

State: implemented for the shared reusable publisher.

Runner: `scripts/policy/workflow/publisher-retry.sh`. Tier: workflow.

The native model requires the same publishing action and inputs for all
three attempts and the same-tag shared draft cleanup. It checks seven
scenarios, covering success on each attempt, a failed cleanup before each
retry, exhaustion and failed preflight. The complete report binds the
workflow, model and selected scenarios.

The cleanup after the final failure is conditioned on `failure()` and
the first publishing attempt's failed outcome. This also catches a
failed intermediate cleanup that prevents later publishing attempts from
running. The runtime cleanup validates the matching draft again before
deleting it. An existing published release or a draft of another tag is
outside that cleanup subject.

```sh
sh scripts/policy/workflow/publisher-retry.sh --workflow .github/workflows/publish-release.yml --out /tmp/publisher-retry.tsv
```

Evidence: `tests/policy-publisher-retry-test.sh` checks the actual shared
workflow and targeted mutations. `tests/delete-draft-release-test.sh`
exercises the runtime draft selector with recorded API payloads.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### publishing-a-release:11 (1565–1580)

Binding: Finding: publish-retry-cleanup: three attempts, delete only same-tag drafts before retries and after final failure, never published releases; cleanup uses first attempt outcome plus failure() to catch intermediate failure; re-run failed jobs unless main workflow changed, then redispatch.

> - **A failed upload must not strand a draft.** `action-gh-release` creates the release as a *draft*,
>   uploads, and publishes (minting the tag) only once every upload succeeds — and it does not retry a
>   failed upload. golang's `1.26.8-mavericks.3` lost one `.pkg` to `other side closed` and sat as a
>   tagless draft: invisible to Renovate, the appcast and every sibling, its ingredient bump unshipped,
>   with only a red run to show for it. So `publish-release.yml` makes three attempts, deleting this
>   tag's draft before each retry (`delete-draft-release.sh`: drafts of exactly this tag, never a
>   published release), and deletes it after the last failure too. **Recovery is "Re-run failed jobs"**
>   — the build artifacts are kept and the tag is still free — unless the caller's `main` gained a
>   workflow change since the run started (the tag then 403s; re-dispatch).
>   **The final cleanup step must key on the FIRST attempt's outcome, not the last.** If it checked
>   `steps.publish3.outcome == 'failure'` instead, a failure in an *intermediate* step (the
>   draft-delete-and-sleep between attempts, not the publish attempt itself) leaves `publish3` at
>   `skipped`, never `failure` — so that condition is silently false, cleanup never runs, and a draft
>   from the first attempt is left stranded with nothing to show for it. Keying on `publish1.outcome`
>   together with `failure()` catches every path that could have created a draft, not just the one
>   where the last attempt is the one that failed.

Run `shipyard-check --list` to discover this workflow contract.
