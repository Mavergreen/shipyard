# notes-readme-next-release

State: planned; no executable enforcement is claimed.

Contract: Replace stale per-repo release-notes README prose with the generated pointer during that repository next-release migration, rather than performing a family-wide sweep.

Intended home: `scripts/release-notes.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:35 (1792–1794)

Binding: Finding: NEW notes-readme-next-release: replace per-repo stale release-notes README with generated pointer in that repo next release migration, not family sweep.

>   The family's per-repo `release-notes/README.md` files still describe the old convention; each is
>   replaced by one generated line pointing here in the migration of that repo's next release, not by a
>   sweep.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
