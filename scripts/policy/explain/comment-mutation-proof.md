# comment-mutation-proof

State: implemented for an explicitly reviewed source-line deletion and shell fixture.

Runner: `scripts/policy/comment-mutation.sh`. Tier: decision.

Commit the source and its shell fixture. Select the load-bearing source line
and the exact assertion failure that shows why it matters. The reviewer
selects the line and verifies that the comment edit preserves the knowledge.

```sh
sh scripts/policy/comment-mutation.sh --root . --suite tests/setup-test.sh \
  --file scripts/setup.sh --delete-line 42 --failure 'FAIL: setup needs a ready marker' \
  --out /tmp/setup-mutation
```

The command runs the shell fixture in two disposable copies of the committed
archive. The baseline must finish with a PASS marker. The mutation must
finish with exit 1 and the reviewed failure. The resulting report binds both
logs to the commit, archive, selected test and before/after source hashes.
Choose an evidence directory outside the source checkout.

Evidence: `tests/policy-comment-mutation-test.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### comments-cite-a-reason-or-they-don-t-exist:4 (3260–3264)

Binding: Finding:  comment-mutation-proof: replace load-bearing redundancy rationale with test proven red by mutation, then delete comment.

> - *"This looks redundant, but it's load-bearing"* → write the mutation-verified test that fails when the
>   line is deleted, then delete the comment. **Mutation-verify it, don't just read it**: break the
>   behaviour the comment was protecting and confirm the test actually goes red. This is not optional —
>   three tests in this convention's own rollout could not fail as first written, and every one was found
>   by breaking the behaviour, not by re-reading the test.

Run `shipyard-check --list` to discover this decision contract.
