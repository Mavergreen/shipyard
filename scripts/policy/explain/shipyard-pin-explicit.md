# shipyard-pin-explicit

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/lifecycle-preflight.sh`. Tier: decision.

Source obligations (frozen skill at 49620af0):

- `shipyard-consume-its-facilities-never-hand-roll-them:20` (lines 205–208): **Pinning shipyard: `@v1` normally, `@vX.Y.Z` when you need to stand still.** `@v1` is a *moving* tag — it advances on every push to shipyard's `main` and reaches every consumer within minutes, which is what makes a shared fix propagate for
- `shipyard-consume-its-facilities-never-hand-roll-them:21` (lines 210–216): Since shipyard cuts `v1.0.N` on every push (`scripts/release-version.sh`, scheme `counter`), every one of those pushes is a real, downloadable, pinnable release. So when `@v1` breaks you and you cannot wait for a fix, pin the previous versi
- `shipyard-consume-its-facilities-never-hand-roll-them:22` (lines 218–219): `gh release list -R Mavergreen/shipyard` shows what is available; `gh api repos/Mavergreen/shipyard/git/ref/tags/v1 --jq .object.sha` says where `@v1` points now.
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
