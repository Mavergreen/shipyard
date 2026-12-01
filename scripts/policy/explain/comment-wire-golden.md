# comment-wire-golden

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-comments.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### comments-cite-a-reason-or-they-don-t-exist:5 (3265–3266)

Binding: Finding:  comment-wire-golden: replace wire/compat warning with golden format test, then delete comment.

> - *A wire-format or compatibility warning* ("this must stay in sync with…", "a stale value here reads as
>   valid") → write the golden test that pins the format, then delete the comment.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
