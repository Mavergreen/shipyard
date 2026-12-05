# comments-minimal

State: implemented for bare comments in opted-in shell and YAML review.

Implementation: `scripts/check-comments.sh --contract comments-minimal`,
also reached through the complete family comment lint. Tier: decision.

The existing structural parser finds bare prose comments without an eligible
reason or a recognized exception. Each standalone comment is considered on
its own. The fixture verifies that a large group of individually cited
comments passes. The reason and citation contracts handle invalid tags or
locators. Reviewers decide whether code or a test can convey the author’s
intended information.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### comments-cite-a-reason-or-they-don-t-exist:2 (3252–3255)

Binding: Finding:  comments-minimal: default no comment; prefer expressive code and informative test failure.

> **Default: no comment.** Prefer making the code say it instead — a named function, a named variable, a
> test whose FAIL message is the sentence you were about to write in a comment. A comment is the one
> artifact in a repo that can be confidently wrong while every test stays green: code that's wrong fails
> something, a comment that's wrong misleads the next reader indefinitely and no gate ever looks at it.

### comments-cite-a-reason-or-they-don-t-exist:3 (3257–3258)

Binding: Finding:  comments-minimal: comments only for knowledge not expressible as tests; next rows give conversions.

> **The test that decides: only things that can't be expressed as tests.** Two shapes an author reaches
> for a comment to justify, and the conversion for each:

### comments-cite-a-reason-or-they-don-t-exist:11 (3291–3294)

Binding: Finding:  comments-minimal: no comment count or density caps; justified comments judged by reason and review.

> **No budget, no density target.** There is no per-file cap, no ratio, no repo-wide ceiling. A cap
> rewards cramming several facts onto one line, and it makes deleting a *needed* comment the cheapest way
> to pass a count. Rarity is supposed to come from the friction of citing a real reason, plus review — not
> from a number.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
