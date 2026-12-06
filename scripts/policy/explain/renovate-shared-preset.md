# renovate-shared-preset

State: implemented checkout rule; adoption and prose retirement remain separate.

Runner: `scripts/policy/rules/renovate.sh`, using the shared strict native JSON model. Tier: checkout.

For a tracked canonical config, the top level is an object with the canonical `https://docs.renovatebot.com/renovate-schema.json` schema string and an `extends` array of strings containing `github>Mavergreen/shipyard`. Extra product managers, rules and presets remain allowed. Equivalent JSON escapes and property order have the same meaning; nested fields or incidental source strings cannot substitute for the top-level metadata. The complete structured model is independently validated and bound to the frozen file path, SHA-256 and JSON format; truncated output or a model for another input blocks inspection. Malformed or duplicate JSON and stale/nonregular input block inspection; measured missing or invalid metadata fails. Missing tracked canonical config is not applicable here. Presence, alternate config locations, external schema validation, effective inherited settings and remote automerge retain separate contracts. No candidate config code is executed.

The ordinary and strict checkout gates use the same native JSON
predicate for tracked canonical config metadata. The top-level
`$schema` is `https://docs.renovatebot.com/renovate-schema.json`.
The top-level string array `extends` names
`github>Mavergreen/shipyard` exactly. Additional presets and
product-owned manager rules remain supported. The shared
`default.json` provides `config:recommended` and boolean
`automerge: true`. The preset exporter protects those values
with `shipyard-check --explain automerge-policy`. Upstream
tracking and product-specific exception requirements use
`shipyard-check --explain ingredient-tracked` and
`shipyard-check --explain automerge-exception`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### renovate-automerge:2 (577–579)

Binding: Finding:  renovate-path and renovate-shared-preset: config at .github/renovate.json, schema/extends plus own upstream manager/rules; shared preset sets recommended and automerge.

> A consumer's Renovate config is **`.github/renovate.json`**: `{"$schema", "extends":
> ["github>Mavergreen/shipyard"]}` plus your upstream manager and rules. The shared preset provides
> `config:recommended` + `automerge: true`.

### new-project-checklist:2 (3813–3816)

Binding: Finding:  renovate-path/renovate-shared-preset/pr-build-required/automerge-enabled/branch-checks-real: canonical config extends preset and upstream manager, PR check or true if no build; prompt automerge needs both repo setting and real required check. Preserve later policy exception to narrow patch/minor rules.

> 1. `.github/renovate.json` (that path; see "Renovate & automerge"): extend shipyard; add the upstream `customManager` + patch/minor rules; ensure a
>    PR check exists (or set `ignoreTests: true` if no build). For *prompt* automerge, enable **Allow
>    auto-merge** AND add **branch protection requiring the build check** — both are needed, and
>    `setup-family-repo.sh settle` writes both (see "Creating a family repo").

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
