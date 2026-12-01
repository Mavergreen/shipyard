# comment-why-retained

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-comments.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### comments-cite-a-reason-or-they-don-t-exist:6 (3268–3270)

Binding: Finding:  comment-why-retained: preserve rationale in new test failure message when converting.

> **A conversion moves the knowledge, it does not drop it.** The *why* goes into the new test's FAIL
> message, so it's still there the moment someone needs it — a test that fails with only "assertion
> failed" has thrown the comment's content away as surely as deleting it would have.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
