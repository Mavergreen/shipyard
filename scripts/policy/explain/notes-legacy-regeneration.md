# notes-legacy-regeneration

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-release-version.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:25 (1741–1747)

Binding: Finding: notes-legacy-regeneration: unminted tag .md refused; minted means tag locally exists on commit other than HEAD, render old prose verbatim minus retired human marker; minted directories skip new sentence checks, old files preserved.

>   **Legacy `.md` prose.** A tag is *minted* when it exists locally on a commit other than `HEAD`
>   (checkouts are fetch-depth 0; publish-release.yml mints the tag after the notes are built). A
>   `release-notes/<TAG>.md` for a tag not minted is refused, with a message naming the directory form.
>   For a minted tag it is published verbatim with no mark required, right after the title and before
>   `### Before you update`, with any `<!-- edited by a human -->` line stripped; `release-notes/<TAG>/` for a
>   minted tag renders without the sentence check, so tightening the check never reddens the
>   regeneration of a published release. Old tags' `.md` files stay as they are.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
