# release-concurrency

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/policy/workflow/model.sh`. Tier: workflow.

Source obligations (frozen skill at 49620af0):

- `release-workflow:16` (lines 1048–1051): - **`concurrency` — a run that can publish is alone in its group and is cancelled by nothing.** Only a `pull_request` supersedes, keyed per ref so a force-push replaces its own predecessor. Everything else — a branch push, a `*-mavericks.*`
- `release-workflow:17` (lines 1052–1057): ```yaml concurrency: group: >- release-${{ github.event_name == 'pull_request' && github.ref || github.run_id }} cancel-in-progress: ${{ github.event_name == 'pull_request' }} ```
- `release-workflow:18` (lines 1058–1064): **`cancel-in-progress: false` was never the protection it looked like.** It protects the run that is EXECUTING and not one that is QUEUED: GitHub keeps only the newest pending run per group and cancels the rest. So the old shape — one share
- `release-workflow:19` (lines 1065–1069): - **Nothing replaced that lock, and nothing needed to.** Two dispatches can now compute the same `-mavericks.(N+1)`; both build, and shipyard's `publish-release.yml` refuses the loser at publish time with a message naming the tag. A wasted 
- `release-workflow:20` (lines 1070–1078): - **Why branch pushes do not supersede, even though superseding would be cheaper.** In every repo in the table's left column (and tailscale, via its bump dispatchers) a push to `main` can publish. Concurrency is resolved when a run is queue
- `release-workflow:21` (lines 1079–1080): - Sign/appcast and publish steps gate on `steps.ver.outputs.release == 'yes'`. Fork PRs never touch `SPARKLE_PRIVATE_KEY` (they resolve `release=no`).
- `release-workflow:22` (lines 1081–1082): - Build jobs run on Linux (`ubuntu-latest`); a macOS job (below) uses `macos-26` (fallback `macos-15`); `actions/*@v7` on new repos.
- `family-conventions-checked-not-just-written-down:7` (lines 3360–3360): | **1, 1b.** `release.yml` declares `concurrency:`, its group IS keyed on `github.run_id`, and `cancel-in-progress` names `pull_request` | A run that can publish must be alone in its group. `cancel-in-progress: false` protects the RUNNING j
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
