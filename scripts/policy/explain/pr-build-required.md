# pr-build-required

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `fleet:configure`. Tier: remote.

Source obligations (frozen skill at 49620af0):

- `renovate-automerge:7` (lines 590–591): **The `ignoreTests` policy (load-bearing):** the preset now defaults **`ignoreTests: false`** — automerge waits for a green build. That only works if **your repo produces a CI status check on Renovate PRs**:
- `renovate-automerge:8` (lines 593–594): - Give `release.yml` a `pull_request: branches: [main]` trigger (or `push: branches: ['**']`) so the build runs on the bump PR. This is what Renovate's automerge waits on.
- `renovate-automerge:9` (lines 595–599): - **A green PR means merging it publishes** (2026-11-22). Every job the publish job depends on runs on the `pull_request` run too, macOS jobs such as `modern-smoke` included. Automerge waits only on the PR run, so a job skipped there can me
- `renovate-automerge:10` (lines 600–601): - A repo with **no build to gate** must set `ignoreTests: true` locally (opt back into blind automerge) — this is the one legitimate use; shipyard itself does it.
- `renovate-automerge:11` (lines 602–604): - **Do not restate `ignoreTests: false` locally** — the preset sets it, and a local copy silently stops tracking the preset the day the preset changes. `check-family-conventions.sh` fails on it. Overriding with a *different* value (`true`, 
- `renovate-automerge:12` (lines 605–605): - **For a green-gated PR to merge *promptly*, native auto-merge needs BOTH** (either alone is inert):
- `renovate-automerge:13` (lines 606–607): 1. the repo's **"Allow auto-merge"** enabled — off by GitHub default: `gh api -X PATCH repos/OWNER/REPO -f allow_auto_merge=true`; and
- `renovate-automerge:14` (lines 608–610): 2. **branch protection on `main` requiring the PR build check** — GitHub only *arms* auto-merge when a required check is pending. Set `strict:false` (no forced rebases) + `enforce_admins:false` (maintainers keep direct-push):
- `renovate-automerge:15` (lines 611–614): ```sh printf '{"required_status_checks":{"strict":false,"contexts":["build"]},"enforce_admins":false,"required_pull_request_reviews":null,"restrictions":null}' \ | gh api -X PUT repos/OWNER/REPO/branches/main/protection --input - ```
- `renovate-automerge:16` (lines 615–618): The context is the build **job name** (`build`, `build-macos`, or a job's `name:` string) — read the exact string from a real check-run first (`gh api repos/OWNER/REPO/commits/main/check-runs --jq '[.check_runs[].name]|unique'`); a typo req
- `release-workflow:1` (lines 1005–1005): ## Release workflow
- `release-workflow:2` (lines 1007–1007): Two release models — **pick by how you publish**:
- `release-workflow:3` (lines 1009–1011): - **Auto-cut on main** — a push to `main` whose upstream has no release yet cuts `<upstream>-mavericks.1` by itself. The publish decision lives in the build job (`steps.ver.outputs.release`). Use this when Renovate merging the bump should *
- `release-workflow:4` (lines 1012–1014): - **Deliberate publish** — build and gate on every push/PR, but publish only from an explicit `workflow_dispatch`. Use this when a human decides when to cut, or the build is too heavy or too risky to release unattended.
- `release-workflow:5` (lines 1016–1018): **Which repo is which** (checked 2026-09-22; a repo's `release.yml` **`ver`/version step is the authority, not its header comment** — a header can drift out of sync with what the step actually does, as clang's did):
- `release-workflow:6` (lines 1020–1020): | auto-cut on a push to `main` | publishes only from a dispatch (or a legacy tag trigger) |
- `release-workflow:7` (lines 1021–1021): |---|---|
- `release-workflow:8` (lines 1022–1022): | golang, openssh, 1password, signal-desktop, swift, ed25519, clang, ca-certs | macho-tools, container-tools, tailscale, porthole, magic-trackpad2, recaulk |
- `release-workflow:9` (lines 1024–1028): tailscale's `release.yml` has no `push: branches:[main]` trigger at all — only tags and `workflow_dispatch` — but a push to its `main` that moves `components/**` is still a release: `release-on-bump.yml` dispatches it with `upstream_release
- `release-workflow:10` (lines 1030–1031): If you cannot say from memory which column a repo is in, read its `release.yml` `ver`/version step before you push to its `main` — in the left column, that push is a release.
- `release-workflow:11` (lines 1033–1033): **Shared shape (both models):**
- `release-workflow:12` (lines 1035–1040): - Three entry points: `push: branches:[main]`, `pull_request: branches:[main]` (the automerge gate), `workflow_dispatch` with a `local_release` boolean (repackage escape hatch). **A new repo adds no `tags:` trigger** — tags are retired as a
- `release-workflow:13` (lines 1041–1041): - `checkout` with `fetch-depth: 0` (version.sh counts tags).
- `release-workflow:14` (lines 1042–1044): - A **`ver` step** (id `ver`) runs `version.sh auto|local`, then **forces `rel=no` unless this run is a push to `refs/heads/main` or an explicit `workflow_dispatch`** (so PRs and non-main-branch pushes never publish); writes `VERSION`; sets
- `release-workflow:15` (lines 1045–1047): - **`gh release create "$TAG" dist/* …` mints the tag itself** — no `git tag`/push, **no PAT**. A `GITHUB_TOKEN`-created tag can't retrigger the workflow, so no second-hop/loop. (Don't reach for `softprops/action-gh-release` + a PAT; `gh re
- `common-mistakes:1` (lines 3919–3919): ## Common mistakes
- `common-mistakes:2` (lines 3921–3922): - Telling the maintainer to add `SPARKLE_PRIVATE_KEY` or `MAVERICKS_VM_KEY` to a repo → they are org secrets every public repo already has; a repo-level copy would shadow the org's.
- `common-mistakes:3` (lines 3923–3923): - Hardcoding the upstream version in a test → self-blocks the next Renovate automerge.
- `common-mistakes:4` (lines 3924–3925): - `ignoreTests: false` (default) but no PR check → automerge **stalls forever**. Add the `pull_request` gate or set `ignoreTests: true`.
- `common-mistakes:5` (lines 3926–3926): - Auto-cutting on main with `cancel-in-progress: true` → a rapid second push cancels the release mid-flight.
- `common-mistakes:6` (lines 3927–3929): - Copying an older repo's **shared-group** `concurrency:` block → a queued publishing run is evicted by the next arrival and its release silently never happens: no tag, nothing red. Key the group on `github.run_id` so a run that can publish
- `common-mistakes:7` (lines 3930–3930): - Adding a PR trigger without the `rel=no unless main` guard → a PR build tries to publish.
- `common-mistakes:8` (lines 3931–3931): - Committing `VERSION`, or building assuming it exists → it's gitignored/workflow-written.
- `common-mistakes:9` (lines 3932–3932): - Reaching for a PAT to create the release tag → `gh release create` mints it under `GITHUB_TOKEN`.
- `common-mistakes:10` (lines 3933–3937): - Pushing a workflow change to a product while one of its release runs is in flight → that run's publish fails `403 Resource not accessible by integration` creating the release. `GITHUB_TOKEN` may not create a tag on a commit whose `.github
- `common-mistakes:11` (lines 3938–3938): - Vendoring shipyard or pinning its action to a SHA → consume `@v1` via the install action.

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
