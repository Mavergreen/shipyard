# state-not-version

State: implemented at the release state decision boundary.

The registered release decision compares complete release records to the canonical state digest. Version text appears in diagnostics. Historical migration renders bytes from the resolved tagged commit before recording a digest.

Existing or intended home: `scripts/release-state.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-release-is-a-declared-state-not-an-event:6 (1466–1475)

Binding: Finding: state-not-version: version match never proves state; migrate prior tags by computing digest with current declaration and values at tag then record once, never infer or guess.

> - **A version match is NEVER a state match, and `release-needed.sh` does not look at the version.**
>   `version.sh auto` returns the *existing* tag's `N` whenever the upstream already has one, so it maps
>   every declared state of a given upstream to **one** version. An earlier cut inferred
>   "already released" from a version match and then backfilled the digest onto the release it had
>   guessed — cementing an unreleased ingredient bump as released, with no later reconcile ever looking
>   again. **To mark a release that predates this design**, compute its digest from the tree it
>   published and record it once, by hand or in a migration workflow:
>   `release-state-record.sh --tag T --digest "$(release-state.sh --ref T)" [--repo R]`. `--ref` renders
>   the *current* declaration using *that revision's* values, which is exactly the question worth
>   asking — a pre-migration tag has no `## Declared state` section of its own.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
