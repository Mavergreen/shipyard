# push-purpose

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/lifecycle-preflight.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### pushing-is-a-request-for-ci-feedback-not-a-save-button:2 (979–981)

Binding: Finding:  push-purpose: push is deliberate request for costly CI and may auto-release; historical runner description context, not universal cancellation assertion.

> Since no branch push supersedes another (see `concurrency` below), **every push you make builds to
> completion** across a family of macOS runners — and in the eight auto-cut repos a push to `main` may also
> cut and publish a release. Pushing is therefore a decision, not a reflex.

### pushing-is-a-request-for-ci-feedback-not-a-save-button:3 (983–984)

Binding: Finding:  push-purpose: batch local commits into a push when CI answer wanted, not each commit.

> - **Push when you want the answer**, not every time you have a commit. A series of commits is one push.
>   Local commits cost nothing; a push costs runner minutes and everyone's feedback latency.

### pushing-is-a-request-for-ci-feedback-not-a-save-button:13 (1008–1009)

Binding: Finding:  push-purpose: empty probe commit only when CI behavior must be observed, delete probe branch afterwards.

> - This is also why an empty "probe" commit is a real cost. Use one when you genuinely need to see CI
>   behave; delete the branch after.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
