# history-first-push-approved

State: planned migration; this entry does not claim portable enforcement.

Prepare the review with
`sh scripts/policy/first-push-review.sh --root PATH --revision COMMIT --ref refs/heads/bootstrap --out REVIEW`.
It records the literal destination and unchanged snapshot and lists every
original commit in order. Incomplete history, merges, unfolded fixups and
changes to the proposed source prevent a report. The report marks evidence
for per-commit execution, provider history and explicit approval as pending.

Existing or intended home: `scripts/shipyard-scaffold.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### new-project-checklist:26 (3922–3926)

Binding: Finding:  history-first-push-approved: before first push rewrite local history to clean sequential passing commits, show maintainer log and obtain explicit approval; never rewrite already-pushed repo; session instructions govern authorization.

> 16. **Before the first push, rewrite the local history into clean, sequential commits** — each one a
>     step a reader can follow in order, each building and passing, with the working-it-out (fixups,
>     reverts, review rounds) folded in. Show the maintainer the resulting `git log` and push only on their
>     okay (maintainer, 2026-09-26: "I will always want this before initial push"). The first push fixes
>     the history for good; a repo that has already been pushed is never rewritten.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
