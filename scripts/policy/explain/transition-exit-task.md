# transition-exit-task

State: implemented for declared, source-bound temporary decisions.
The checkout gate requires a unique plan row in `transition-exits.tsv` for
each temporary decision. Compatibility patches use the existing
`compatibility-decisions.tsv` records and published-release or
upstream-commit triggers.

An implementation transition can be recorded in `transition-decisions.tsv`.
Each tab-separated row names its task ID, the tracked temporary
implementation path reviewed, and the SHA-256 of those source bytes.
The accompanying `transition-exits.tsv` row repeats the task ID, path and
digest, then names `tracked-path`, the expected regular file that will
contain the shared implementation, and `adopt-shared-implementation`.

The gate checks the decision and plan records together. Whether to
accept the temporary implementation remains a reviewer decision.

Implementation is in `scripts/policy/rules/transitions.sh`. Tier is checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:21 (215–221)

Binding: On breakage choose a real prior immutable release, document why and how the pin exits back to @v1; look up the current patch rather than copying a stale literal.

> Since shipyard cuts `v1.0.N` on every push (`scripts/release-version.sh`, scheme `counter`), every one of those
> pushes is a real, downloadable, pinnable release. So when `@v1` breaks you and you cannot wait for a
> fix, pin the previous version — `uses: Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1.0.<N>`,
> where `<N>` is a real patch number from `gh release list -R Mavergreen/shipyard` (pick the release
> before the bad one) — and move back to `@v1` afterwards. Say why in the diff, so the pin has an exit.
> Never copy a specific `<N>` from this doc: the count advances on every push to shipyard's `main`, so
> any literal written here is stale by the time you read it — always look up the current one.

### a-transitional-decision-without-an-exit-task-is-a-permanent-one:2 (3214–3218)

Binding: Finding:  transition-exit-task: accepting transitional compromise creates task with explicit exit condition at acceptance time.

> When a review accepts something as transitional — "for now", "until X is
> factored out", "a defensible first step" — **that acceptance must create a
> task, with the exit condition written down.** Otherwise the transitional state
> becomes the permanent state, silently, and the reasoning that justified it is
> buried in a review nobody re-reads.

### a-transitional-decision-without-an-exit-task-is-a-permanent-one:5 (3238–3240)

Binding: Finding:  transition-exit-task: specify concrete condition and action when compromise accepted, not vague for-now.

> - **Name the exit condition when you accept the compromise**, not later:
>   "delegate by subprocess until `ordinals` is extracted; then convert" is a
>   task. "Defensible for now" is not.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
