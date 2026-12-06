# automerge-enabled

State: implemented in the explicit remote tier.

Native authority: `scripts/policy/remote.sh`; authenticated observations: `mavergreen-fleet configure`. Tier: remote.

The native exporter binds this registry rule to the existing `github-automerge` capability and the complete source revision. Fresh readable `true` from the exact repository endpoint passes. A verified `false` fails and proposes the scoped API operation. Unavailable, malformed or mismatched metadata blocks. `shipyard-check --repo-state` retains the checkout prerequisites and validates the complete Fleet report before exposing this verdict. The default checkout stays offline. Required-check producers, per-update merge policy, runtime credentials and adoption keep their own contracts.

Run `shipyard-check --fleet-configure-ready` before adopting the Fleet configuration path. The probe binds the selected host executable by SHA-256 and reads its reported version and single-repository configure options from an isolated host workspace. Verify the selected bytes against the published release artifact before relying on that release in local or CI callers. The repository audit separately evaluates credentials and provider observations.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### renovate-automerge:12 (611–611)

Binding: Finding:  automerge-enabled/branch-checks-real: both repo auto-merge and required PR check necessary for prompt native auto-merge; lead-in to :13/:14.

> - **For a green-gated PR to merge *promptly*, native auto-merge needs BOTH** (either alone is inert):

### renovate-automerge:13 (612–613)

Binding: Finding:  automerge-enabled: enable repository Allow auto-merge, API is example.

>   1. the repo's **"Allow auto-merge"** enabled — off by GitHub default:
>      `gh api -X PATCH repos/OWNER/REPO -f allow_auto_merge=true`; and

### new-project-checklist:2 (3813–3816)

Binding: Finding:  renovate-path/renovate-shared-preset/pr-build-required/automerge-enabled/branch-checks-real: canonical config extends preset and upstream manager, PR check or true if no build; prompt automerge needs both repo setting and real required check. Preserve later policy exception to narrow patch/minor rules.

> 1. `.github/renovate.json` (that path; see "Renovate & automerge"): extend shipyard; add the upstream `customManager` + patch/minor rules; ensure a
>    PR check exists (or set `ignoreTests: true` if no build). For *prompt* automerge, enable **Allow
>    auto-merge** AND add **branch protection requiring the build check** — both are needed, and
>    `setup-family-repo.sh settle` writes both (see "Creating a family repo").

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
