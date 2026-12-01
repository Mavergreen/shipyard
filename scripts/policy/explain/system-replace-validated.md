# system-replace-validated

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/package-system-replace.sh`. Tier: runtime.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### system-replacement-10-9-only:4 (2985–2986)

Binding: Finding: system-replace-validated: refuse real directory on system or tree side; files/symlinks only.

> - **Files and symlinks only**: a real directory on either side — the system path or the tree path
>   — is refused.

### system-replacement-10-9-only:5 (2987–2990)

Binding: Finding: system-replace-validated: validate every entry shape, contained target existence and saved-path drift before any mutation; save originals then link, changed saved target requires restore first.

> - **Everything is validated before anything changes** — each entry's shape (the key absolute, the
>   value tree-relative, no `.` or `..`), that the target exists in the tree, and that no path saved
>   once has since changed (that one says to run `system-restore` first). Then each original is saved
>   under `var/system-replace/<product>/` and replaced by a link into the tree.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
