# version-rechecked

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `.github/workflows/publish-release.yml`. Tier: workflow.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:12 (813–816)

Binding: Finding:  existing-tag-refused/version-rechecked: concurrent counter derivations can collide; later publish refuses, next shipping push includes both, rename notes to new N; retain unreleased-change revisit.

> - **`counter`: two quick pushes can derive the same N.** Both runs see the same last tag; the later
>   one is refused at publish (the tag exists), and the next shipping push releases both changes under
>   the next N. Notes committed under the refused N must then be renamed to the N that push derives.
>   Revisit if a refused run ever leaves a change unreleased after the next shipping push.

### publishing-a-release:4 (1506–1507)

Binding: Finding: version-rechecked/notes-required: publisher rederives version at target commit and rejects mismatch or missing committed notes before upload.

>   `publish-release.yml` re-derives the version at the commit it publishes and refuses a mismatch, or a
>   version with no committed notes, before any upload.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
