# comment-mutation-proof

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-comments.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### comments-cite-a-reason-or-they-don-t-exist:4 (3228–3232)

Binding: Finding:  comment-mutation-proof: replace load-bearing redundancy rationale with test proven red by mutation, then delete comment.

> - *"This looks redundant, but it's load-bearing"* → write the mutation-verified test that fails when the
>   line is deleted, then delete the comment. **Mutation-verify it, don't just read it**: break the
>   behaviour the comment was protecting and confirm the test actually goes red. This is not optional —
>   three tests in this convention's own rollout could not fail as first written, and every one was found
>   by breaking the behaviour, not by re-reading the test.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
