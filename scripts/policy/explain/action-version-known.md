# action-version-known

State: implemented at the action version resolution boundary.

The install action resolves a full `vX.Y.Z` ref directly and resolves a moving line tag against the remote's immutable version tags at the same commit. Annotated and lightweight tags are supported. A missing or ambiguous release produces an explicit resolution failure.

The resolver reports an unsupported ref before consulting tag objects,
even if an arbitrary alias happens to point to a release commit.

Existing or intended home: `scripts/resolve-action-version.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:11 (155–162)

Binding: Resolve action version from the consumer-pinned remote ref rather than missing action-checkout Git metadata.

>   **A GitHub Action's own checkout has no `.git`.** The runner unpacks an action as a tarball, not a
>   clone, so anything inside `install@v1` that tries to derive a version by reading tags
>   (`release-version.sh`'s normal method) finds no repository and silently falls back to the bare
>   line — every consumer's installed shipyard once reported `"1.0"` this way, an unidentifiable
>   install. `scripts/resolve-action-version.sh` is the fix: it resolves the version from the *ref the
>   consumer pinned* (`@v1`, `@v1.2.3`) against the remote instead of trying to derive it from commits
>   that were never checked out. Any action that needs to know its own version, not just shipyard's,
>   hits this same wall.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
