# automerge-enabled

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `fleet:configure`. Tier: remote.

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
