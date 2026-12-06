# release-model-declared

State: implemented in the source-bound Linux release preflight.

The tracked version job and the publisher's exact decision input determine the
model. Deliberate publication requires an explicit main dispatch, with push
and pull-request workflows reaching the version gate. Direct port auto-cut
uses the unminted derived tag decision and preserves its explicit local mode.
The shared shipping decision runs on main pushes only. An unsupported recipe,
changed source, or an unbound publisher cannot establish a model.

The inventory-free packaged route uses the shared shipping decision and
explicit local dispatch. Explicit branches, including branches other than
main, remain reachable under this modeled route. An automated reconcile
caller can bind its own run token with `contents: read` and the exact GitHub
repository. The source check establishes those inputs and their wiring. The
reconcile operation measures the release inventory at runtime.

Existing or intended home: `scripts/policy/workflow/model.sh`. Tier: workflow.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### canonical-templates-copy-these-not-the-others:6 (68–68)

Binding: Use the deliberate-publish examples when main does not auto-cut releases.

> | macho-tools, container-tools | the **deliberate-publish** release model (see below) | when you don't auto-cut on main |

### release-workflow:2 (1013–1013)

Binding: Finding:  release-model-declared: choose auto-cut or deliberate model based on publishing intent.

> Two release models — **pick by how you publish**:

### release-workflow:3 (1015–1017)

Binding: Finding:  release-model-declared/publish-eligible: auto-cut on main new upstream with build-derived decision, when Renovate merge itself should release.

> - **Auto-cut on main** — a push to `main` whose upstream has no release yet cuts
>   `<upstream>-mavericks.1` by itself. The publish decision lives in the build job
>   (`steps.ver.outputs.release`). Use this when Renovate merging the bump should *itself* release.

### release-workflow:4 (1018–1020)

Binding: Finding:  release-model-declared: deliberate model builds/gates on push and PR, publishes only explicit workflow_dispatch.

> - **Deliberate publish** — build and gate on every push/PR, but publish only from an explicit
>   `workflow_dispatch`. Use this when a human decides when to cut, or the build is too heavy or too risky
>   to release unattended.

### release-workflow:5 (1022–1024)

Binding: Finding:  release-model-declared: inspect workflow actual version step, not stale header; historical repo list not a permanent requirement.

> **Which repo is which** (checked 2026-09-22; a repo's `release.yml` **`ver`/version step is the
> authority, not its header comment** — a header can drift out of sync with what the step actually does,
> as clang's did):

### new-project-checklist:6 (3827–3831)

Binding: Finding:  release-model-declared/version-derived/version-linux-gate/release-concurrency: shared version, nonmain publish guard, Linux gate and run_id/PR concurrency. RULING old gh release create superseded by shared publish-release action, preserve token/no PAT.

> 5. `release.yml`: pick a release model; three triggers; a `ver` step that takes the version from
>    `release-version.sh` with the non-main guard; a `version-check` job on `ubuntu-latest`, in the
>    `needs:` of every macOS job and the publish job (checks 40b, 40c); `gh release create`; the `concurrency:` block from "Release workflow" above — group keyed on `github.run_id`,
>    `cancel-in-progress` naming `pull_request`. (Not `cancel-in-progress: false`: it protects the
>    RUNNING run, not the QUEUED one, and the gate rejects it.)

Run `sh scripts/check-linux-preflight.sh` from the product checkout using the
installed or checked-out Shipyard scripts. A product's family-conventions caller
can set `linux-preflight: true` to run the same source check in CI.
