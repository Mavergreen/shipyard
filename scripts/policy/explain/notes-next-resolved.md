# notes-next-resolved

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-release-version.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:19 (1707–1709)

Binding: Finding: notes-next-resolved: write next/kind for semver, derive release version, rename next directory to tag then write changes; remaining next fails.

>   **The `next/` workflow** (the directory is named for a version that does not exist yet): write
>   `release-notes/next/kind` (semver only), run `release-version.sh --product <short>`, rename
>   `release-notes/next` to the tag it prints, then write `changes/`. A `next/` left in place is refused.

### release-notes:24 (1737–1739)

Binding: Finding: version-derived/notes-next-resolved: derive TAG at release commit, counter collision requires directory rename, notes commits do not move date version.

>   **Naming `<TAG>` before the release exists:** run `sh "$SHIPYARD_SCRIPTS/release-version.sh" --product
>   <short>` at the commit that will be released; for `counter`, rename the directory if another release
>   lands first. `release-notes/` is not own code, so committing the notes does not move a date version.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
