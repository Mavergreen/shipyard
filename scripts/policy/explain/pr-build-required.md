# pr-build-required

State: implemented for a supplied Fleet current Renovate PR report
with an observed named direct shared-CMake build step.

Pass the Fleet `preflight --check-context` JSON to
`sh scripts/policy/remote.sh pull-build-report --repo OWNER/NAME --pull-request N --expected-head SHA --expected-base SHA --check-context NAME --workflow-source FILE --build-step NAME`.
The receiver checks the exact applicable workflow bytes, the observed
Renovate author, the named direct configure/build recipe, and the same
current PR job attempt. Each observed step must have a unique positive
step number within that attempt. A reported failed step retains its
failure conclusion. This scope proves a real PR build step, while the success
of the build, all provider settings, and any explicit no-build
Renovate exception have their own evidence.

Existing or intended home: `fleet:configure`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### renovate-automerge:7 (596–597)

Binding: Finding:  automerge-policy/pr-build-required: preset ignoreTests false requires real Renovate PR status before automerge.

> **The `ignoreTests` policy (load-bearing):** the preset now defaults **`ignoreTests: false`** — automerge
> waits for a green build. That only works if **your repo produces a CI status check on Renovate PRs**:

### renovate-automerge:8 (599–600)

Binding: Finding:  pr-build-required: release.yml pull_request main or push all branches produces bump PR build; ensure real check.

> - Give `release.yml` a `pull_request: branches: [main]` trigger (or `push: branches: ['**']`) so the
>   build runs on the bump PR. This is what Renovate's automerge waits on.

### contributor-access-who-may-push-to-main:3 (728–730)

Binding: Finding:  contributor-role/pr-build-required: outside contributors default Write, branch to PR to green build and merge.

> - **Gated contributor (the default — use it for outside contributors).** Grant Write; they work
>   branch → PR → green build → merge (auto-merge lands it once green). Their changes stay behind the
>   build gate.

### release-workflow:12 (1041–1046)

Binding: Finding:  pr-build-required/no-tag-trigger: main push, PR main, dispatch local_release entry points; no tag trigger for new repos, existing tags retired. Reconcile later no-tag-trigger rule requiring removal across all workflows.

> - Three entry points: `push: branches:[main]`, `pull_request: branches:[main]` (the automerge gate),
>   `workflow_dispatch` with a `local_release` boolean (repackage escape hatch). **A new repo adds no
>   `tags:` trigger** — tags are retired as a release input; a `workflow_dispatch` covers every case a
>   tag used to (`gh workflow run … --ref <any ref>`). Most existing product repos still carry a
>   `push: tags: ['*-mavericks.*']` trigger (checked 2026-09-26); it is legacy, to be removed, not a
>   pattern to copy.

### new-project-checklist:2 (3813–3816)

Binding: Finding:  renovate-path/renovate-shared-preset/pr-build-required/automerge-enabled/branch-checks-real: canonical config extends preset and upstream manager, PR check or true if no build; prompt automerge needs both repo setting and real required check. Preserve later policy exception to narrow patch/minor rules.

> 1. `.github/renovate.json` (that path; see "Renovate & automerge"): extend shipyard; add the upstream `customManager` + patch/minor rules; ensure a
>    PR check exists (or set `ignoreTests: true` if no build). For *prompt* automerge, enable **Allow
>    auto-merge** AND add **branch protection requiring the build check** — both are needed, and
>    `setup-family-repo.sh settle` writes both (see "Creating a family repo").

### common-mistakes:4 (3985–3986)

Binding: When ignoreTests is false, a PR gate is required; explicitly choosing ignoreTests true is the alternative.

> - `ignoreTests: false` (default) but no PR check → automerge **stalls forever**. Add the `pull_request`
>   gate or set `ignoreTests: true`.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
