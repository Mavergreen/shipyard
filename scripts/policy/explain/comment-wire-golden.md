# comment-wire-golden

State: implemented for a reviewed wire producer and committed golden fixture.

Runner: `scripts/policy/comment-golden.sh`. Tier: decision.

Select the shell producer, the committed bytes its consumer expects and the
specific diagnostic that preserves why the format matters. A repository
test can call the command to compare actual stdout against the fixture.

```sh
sh scripts/policy/comment-golden.sh --root . --producer scripts/render-feed.sh \
  --golden tests/fixtures/feed.xml --failure 'FAIL: older updaters require the fixture feed format' \
  --out /tmp/feed-golden -- fixture-input
```

The complete report binds the commit, producer, invocation and exact observed
bytes. It publishes only after the producer succeeds and matches the fixture.
Review covers the choice of producer, the expected bytes and the comment edit.

Evidence: `tests/policy-comment-golden-test.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### comments-cite-a-reason-or-they-don-t-exist:5 (3265–3266)

Binding: Finding:  comment-wire-golden: replace wire/compat warning with golden format test, then delete comment.

> - *A wire-format or compatibility warning* ("this must stay in sync with…", "a stale value here reads as
>   valid") → write the golden test that pins the format, then delete the comment.

Run `shipyard-check --list` to discover this decision contract.
