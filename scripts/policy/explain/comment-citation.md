# comment-citation

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-comments.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### comments-cite-a-reason-or-they-don-t-exist:9 (3280–3286)

Binding: Finding:  comment-citation: spec tag first line includes locatable path/known file extension/date/numbered decision; indented continuation free prose.

> - **`# spec:`** — a pointer to where a decision lives, and the **tag line itself must carry a locatable
>   citation**: a path, a filename with a known extension, a `YYYY-MM-DD` date, or a numbered
>   decision/check/ruling (`check 14`, `decision 3`). Continuation lines, indented under the tag, stay
>   free prose — only the first line is checked. This is enforced, not aspirational: a review found 111 of
>   202 `# spec:` tags under `tests/` were the original untagged comment with a four-character prefix
>   bolted on — the closed set drifting into the catch-all it exists to prevent — and the tag-line rule
>   closed it (2026-09-13).

### comments-cite-a-reason-or-they-don-t-exist:13 (3308–3311)

Binding: Finding:  comment-citation: gate checks cited reason not truth; reviewer verifies factual accuracy.

> **The gate checks that a reason is cited, never that it's true.** All three false claims that prompted
> this convention — a parser claim, a conformance-checker claim, a stale-marker claim, each wrong and each
> sounding authoritative — would have passed a citation check outright. Truth still costs a reviewer; this
> convention buys back volume, not correctness.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
