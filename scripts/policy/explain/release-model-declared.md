# release-model-declared

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/policy/workflow/model.sh`. Tier: workflow.

Source obligations (frozen skill at 49620af0):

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

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
