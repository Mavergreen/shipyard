# release-wire-migration

State: implemented at the release state decision boundary.

The release decision treats a present unsupported or malformed digest as unreadable and blocks publication when no valid state match exists. Historical repair computes the digest from the original tag, and the shared writer requires a valid current digest and explicit replacement of the unreadable marker.

Existing or intended home: `scripts/release-state.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-release-is-a-declared-state-not-an-event:7 (1476–1482)

Binding: Finding: publish-eligible/release-wire-migration: automatic publishing main only, human dispatch any ref; wire format bump recomputes and rerecords tag digests, never republish; unreadable marker blocks until migration.

> - **Two rules an implementer otherwise gets wrong.** An automatic publish also requires
>   `refs/heads/main` — the digest says whether a state *should* be released, not whether it is
>   *declared*; a `workflow_dispatch` may target any ref, because a human choosing one IS the
>   declaration. And the rendering is a **wire format**: changing it invalidates every recorded digest,
>   so a format bump means recompute, never republish — recompute each affected release's digest with
>   `--ref <tag>` and re-record it. Until then `release-needed.sh` refuses to publish rather than read
>   an unreadable marker as an absent one.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
