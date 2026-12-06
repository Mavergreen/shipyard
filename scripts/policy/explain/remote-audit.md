# remote-audit

State: implemented for the observed repository settings. Fleet reads auto-merge and the effective classic and active ruleset protections. The native audit compares the complete branch-protection observation with every exact context declared by the source workflows. It reports a missing required context as drift and unreadable protection as unavailable. Proving an actual pull-request producer and successful check run remains a separate contract.

On a workflow-free checkout, a not-applicable result requires a fresh, complete classic and ruleset observation bound to the selected `main` revision. A missing or malformed provider rule type blocks that result.

Run `sh scripts/audit-repo-settings.sh` from a Shipyard checkout or run `sh <prefix>/share/cmake/MavericksShipyard/scripts/audit-repo-settings.sh` from an installation. The audit uses the `gh` credential for read access to the organization's repositories and their settings.

It reports visibility, topics, auto-merge and readable classic checks for active release workflows among repositories visible to that credential. One typed response binds the repository name, visibility and auto-merge evidence. Active release workflows require a Boolean auto-merge observation. The legacy audit compares classic protection with release and one-hop local reusable workflow jobs read at one observed main commit. It rechecks main before drawing a conclusion about protected job names. Detected drift or unavailable required settings, workflow source, or classic protection produces a nonzero exit. The `NONE` label describes a successfully read empty classic context list. Establishing that a check actually ran on the current pull request requires a separate observation.

Existing or intended home: `fleet:configure`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.
The historical summaries below use broader wording for the legacy audit.

### renovate-automerge:17 (626–631)

Binding: Finding:  remote-audit: audit auto-merge setting and branch protection through API, checkout-only checker cannot certify remote state.

> **These two settings are the only conventions the gate cannot check — audit them.**
> `check-family-conventions.sh` reads a checkout, so every rule it enforces is file-shaped. "Allow
> auto-merge" and branch protection are GitHub repo state, reachable only through the API, and no
> `renovate.json` preset can set them. They drifted exactly that way: four repos created 2026-08-02 to
> 08-04 had neither, so their Renovate bumps never merged — signal-desktop's Signal 8.26.0 sat green
> and unmerged for a month with nothing anywhere going red.

### renovate-automerge:18 (633–635)

Binding: Finding:  remote-audit: run shared audit-repo-settings with gh/admin, nonzero when green bump cannot merge; actual permissions are prerequisite.

> Run `sh scripts/audit-repo-settings.sh` (needs `gh`, and admin — reading branch protection is
> admin-only, which is why this is not a CI gate). It prints both settings for every product repo and
> exits non-zero when a green bump could not merge.

### creating-a-family-repo:8 (3780–3781)

Binding: Finding:  repo-settle-complete/remote-audit: settle idempotent on existing repo, audit settings detects drift.

> `settle` is idempotent, so it also brings an existing repo back in line;
> `sh scripts/audit-repo-settings.sh` lists every repo that has drifted.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
