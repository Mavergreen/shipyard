# run-queue-inspected

State: implemented in lifecycle preflight. The report requires a fresh, complete run observation and enumerates active runs associated with the proposed target. The report supplies evidence for maintainer review.

Existing or intended home: `scripts/lifecycle-preflight.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### pushing-is-a-request-for-ci-feedback-not-a-save-button:4 (985–987)

Binding: Finding:  run-queue-inspected: inspect existing main runs before pushing to avoid queueing needless builds.

> - **Look at what is already running first.** `gh run list --branch main --limit 5` (add `-R
>   Mavergreen/<repo>` from elsewhere). Queuing another build behind three in-flight ones delays the
>   answer you actually came for.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
