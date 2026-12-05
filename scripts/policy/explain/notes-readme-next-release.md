# notes-readme-next-release

State: implemented for the legacy notes README in a selected committed release proposal.

Contract: Replace stale per-repo release-notes README prose with the generated pointer during that repository next-release migration, rather than performing a family-wide sweep.

The native `lifecycle-preflight.sh --operation release` reads the legacy
README from the selected committed repository snapshot. Stale prose fails
this release review. Missing legacy files are outside the migration.
An unresolved tracked file blocks the observation. The ordinary push
preflight leaves this release-specific review to the selected release.

Generate the replacement pointer for the selected repository with
`scripts/release-notes.sh --readme-pointer`. That command prints one
Markdown link to the shared Release notes guide.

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
