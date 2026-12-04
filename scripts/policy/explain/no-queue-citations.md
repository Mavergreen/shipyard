# no-queue-citations

State: implemented in the native checkout tier.

Runner: `scripts/policy/rules/checkout.sh`. Tier: checkout.

Contract: Refuse tracked authored numbered queue and backlog citations, including
citations wrapped across comment lines. Inspect tracked links by their recorded
target text and apply the same verified vendored exclusions as the privacy check.

Evidence: `tests/policy-queue-citations-test.sh` exercises the public report.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### where-superpowers-working-files-go:4 (3341–3345)

Binding: Finding:  no-queue-citations/working-files-private: no tracked reference to ephemeral working artifacts/task/review; explain underlying reason, ignore and untrack .idea and .superpowers, no tracked backlog or queue-number references.

> They are ephemeral: a plan describes a transition, not a system, and is wrong about the system it
> produced once the transition lands. So no tracked file cites one of them, or a plan task, review
> finding or round: write the reason in, where a reader without the file can use it. `.idea/` (an IDE's
> per-user state) is likewise ignored and never tracked. Check 27 below enforces both, and fails a tracked
> backlog by any of its usual names, and a tracked line citing a queue entry by number.

### family-conventions-checked-not-just-written-down:34 (3419–3419)

Binding: Finding:  working-files-private/no-queue-citations: check27 explicit .superpowers/.idea ignore, no tracked private directories/backlog or numbered queue references including wrapped lines.

> | **27.** `.gitignore` has a line ignoring `.superpowers/` and one ignoring `.idea/` (`.superpowers/`, `/.superpowers/`, `.superpowers` or `/.superpowers`, likewise for `.idea`), no file is tracked under `.superpowers/`, `docs/superpowers/` or `.idea/`, and no backlog is tracked anywhere (a file named `BACKLOG`, `QUEUE` or `TODO`, any case, bare or `.md`, `.markdown` or `.txt`), and no tracked line cites a queue entry by number (`QUEUE #n`, `BACKLOG #n`, also when a line break splits the name from the number) | Superpowers specs, plans, ledgers and backlogs are ephemeral: a plan describes a transition, not a system, and once the transition lands the plan is wrong about the system it produced. Committed, it reads as documentation and misleads the next reader (and `docs/superpowers/` is not a place the family uses at all). An IDE's per-user state is the user's, not the project's: committed, it churns on every checkout and fights each contributor's own settings. Both belong in the working tree and out of history, and an ignore line alone is not enough, since it does nothing for a file already tracked, so the check asks git as well. A backlog is the same kind of file under another name: two repos kept theirs as a tracked `BACKLOG.md`, and a code comment cited an entry by number. A citation resolves only in the checkout that has the queue, so a reader elsewhere gets a number and no reason |

Run `shipyard-check --root ROOT` for checkout results.
