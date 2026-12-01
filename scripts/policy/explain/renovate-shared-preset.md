# renovate-shared-preset

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### renovate-automerge:2 (571–573)

Binding: Finding:  renovate-path and renovate-shared-preset: config at .github/renovate.json, schema/extends plus own upstream manager/rules; shared preset sets recommended and automerge.

> A consumer's Renovate config is **`.github/renovate.json`**: `{"$schema", "extends":
> ["github>Mavergreen/shipyard"]}` plus your upstream manager and rules. The shared preset provides
> `config:recommended` + `automerge: true`.

### new-project-checklist:2 (3752–3755)

Binding: Finding:  renovate-path/renovate-shared-preset/pr-build-required/automerge-enabled/branch-checks-real: canonical config extends preset and upstream manager, PR check or true if no build; prompt automerge needs both repo setting and real required check. Preserve later policy exception to narrow patch/minor rules.

> 1. `.github/renovate.json` (that path; see "Renovate & automerge"): extend shipyard; add the upstream `customManager` + patch/minor rules; ensure a
>    PR check exists (or set `ignoreTests: true` if no build). For *prompt* automerge, enable **Allow
>    auto-merge** AND add **branch protection requiring the build check** — both are needed, and
>    `setup-family-repo.sh settle` writes both (see "Creating a family repo").

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
