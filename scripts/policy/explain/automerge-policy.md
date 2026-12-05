# automerge-policy

State: implemented for the shared preset exporter, identified by its tracked
`scripts/renovate.pin`. Its frozen `default.json` must enable automerge and
require passing checks at the top level. The runner checks the canonical
inherited preset and rejects nested overrides that would alter that default
for individual update types or package rules. Real repository branch checks
and consumer exceptions have their own contracts.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### renovate-automerge:7 (596–597)

Binding: Finding:  automerge-policy/pr-build-required: preset ignoreTests false requires real Renovate PR status before automerge.

> **The `ignoreTests` policy (load-bearing):** the preset now defaults **`ignoreTests: false`** — automerge
> waits for a green build. That only works if **your repo produces a CI status check on Renovate PRs**:

### renovate-automerge:25 (668–671)

Binding: Finding:  automerge-policy: all patch/minor/major ship if green; fix forward; most repos need no packageRules.

> **Automerge policy: if it builds and passes, it ships** — patch, minor **and** major alike. The build
> is the gate (`ignoreTests: false`), and breakage that gets through is fixed forward in a
> `-mavericks.N+1` release, which costs less than a human reviewing every routine bump. Most repos
> therefore need **no `packageRules` at all**.

### consolidation-backlog:7 (3940–3942)

Binding: Finding:  automerge-policy/automerge-exception: completed preset ship-if-green all severities, only build-green-but-wrong reasoned exception.

> - [x] Automerge policy stated in the preset — done 2026-07-30. **Ship-if-green**: patch, minor and
>       major automerge once the build passes; fix forward in a `-mavericks.N+1` release. Exceptions
>       only where a bad bump would build fine and be wrong, and the gate demands the reason

### common-mistakes:4 (3985–3986)

Binding: When ignoreTests is false, a PR gate is required; explicitly choosing ignoreTests true is the alternative.

> - `ignoreTests: false` (default) but no PR check → automerge **stalls forever**. Add the `pull_request`
>   gate or set `ignoreTests: true`.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
