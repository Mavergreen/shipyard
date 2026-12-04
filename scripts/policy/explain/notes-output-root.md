# notes-output-root

State: implemented in the shared release notes operation.

The registered renderer resolves relative output paths from the product root. An absolute path remains available when a caller needs another destination.

Contract: Relative release-notes --out paths resolve from repository root; callers operating elsewhere use an absolute or explicitly rooted path.

Intended home: `scripts/release-notes.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:4 (1605–1612)

Binding: Finding: notes-product-noun/notes-floor-agrees/notes-bounded: bare noun, min-os only relevant 10.9 pkg, --line accepts tag-prefix form; NEW notes-output-root: relative --out resolves from repo root, use absolute/rooted path from elsewhere.

>   `--product` is the BARE product noun; the script composes the family's prose register
>   (`## OpenSSH 9.9p2 for Mavericks (9.9p2-mavericks.6)`, and `## Porthole 20260802.6` for a
>   self-upstream product that is its own upstream). `--min-os` emits the install-floor line — omit it
>   for a product that is not a 10.9 `.pkg`. `--line` scopes the baseline for a repo shipping parallel
>   lines (golang's `1.26`); it is normalized internally, so both `1.26` and `1.26.*` work.
>   The generator `cd`s to the repo root before it runs, so **`--out` resolves against the repo root**,
>   not the caller's cwd — a relative path from a subdirectory (a `build/` step, say) will not land where
>   you typed it; pass an absolute path or one rooted at `$MAVERICKS_ROOT` from anywhere but the root.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
