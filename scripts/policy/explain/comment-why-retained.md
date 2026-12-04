# comment-why-retained

State: implemented for the reviewed mutation and golden conversion operations.

Runner: `scripts/policy/comment-conversion.sh`. Tier: decision.

Select `mutation` or `wire` and pass that operation's options. Both require
the reviewed `FAIL:` diagnostic and preserve it in the complete evidence.
The mutation operation confirms the test actually ends with the selected
diagnostic. The golden comparator emits it when observed bytes drift.
The reviewer checks that the diagnostic explains why the original comment
mattered.

Evidence: `tests/policy-comment-mutation-test.sh` and
`tests/policy-comment-golden-test.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### comments-cite-a-reason-or-they-don-t-exist:6 (3268–3270)

Binding: Finding:  comment-why-retained: preserve rationale in new test failure message when converting.

> **A conversion moves the knowledge, it does not drop it.** The *why* goes into the new test's FAIL
> message, so it's still there the moment someone needs it — a test that fails with only "assertion
> failed" has thrown the comment's content away as surely as deleting it would have.

Run `shipyard-check --list` to discover this decision contract.
