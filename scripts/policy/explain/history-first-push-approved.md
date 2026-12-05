# history-first-push-approved

State: implemented for matching a supplied named maintainer decision to the
exact local review. Per-commit execution and provider history need their own
evidence.

Prepare the review with
`sh scripts/policy/first-push-review.sh --root PATH --revision COMMIT --ref refs/heads/bootstrap --out REVIEW`.
It records the literal destination and unchanged snapshot and lists every
original commit in order. Incomplete history, merges, unfolded fixups and
changes to the proposed source prevent a report. The report marks evidence
for per-commit execution, provider history and explicit approval as pending.

Validate a supplied decision with
`sh scripts/policy/first-push-eligibility.sh --root PATH --revision COMMIT --ref refs/heads/bootstrap --maintainer LOGIN --maintainer-id ID --decision FILE`.
Supply the decision file from outside the proposed checkout. It starts with
`schema` and `shipyard-first-push-approval/v1`, separated by a tab. Provide one
tab-separated `identity` row for each of `repository`, `ref`, `revision`,
`proposal-sha256`, `maintainer-login`, `maintainer-id`, and `decision`.
Use `approve-first-push` as the decision value and take the encoded ref from
the review. `proposal-sha256` is the SHA-256 of the complete review file. Close
with an `end` row counting the seven identity records.

The verifier builds a fresh proposal from the committed source and compares
its complete digest with the decision. Its report records the supplied
maintainer identity and `execution-authority=none`. Repository history and
approval authenticity remain evidence to establish before requesting a push.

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
