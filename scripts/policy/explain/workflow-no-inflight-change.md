# workflow-no-inflight-change

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/cut-release.sh`. Tier: remote.

Source obligations (frozen skill at 49620af0):

- `cutting-a-release:1` (lines 3695–3695): ## Cutting a release
- `cutting-a-release:2` (lines 3697–3703): **`sh scripts/cut-release.sh REPO`** cuts a release of `Mavergreen/REPO`, by a human or an agent alike. It refuses while a run of the repo's `release.yml` is queued or running on the ref; dispatches `release.yml` on `main` (`--ref` for anot
- `cutting-a-release:3` (lines 3705–3709): Use it rather than `gh workflow run` by hand: the repos' dispatch inputs differ today (six shapes across eleven repos on 2026-10-18), so the right `-f` is per repo, and a re-run of a failed release loses the ref shipyard's install action re
- `cutting-a-release:4` (lines 3711–3715): **Don't change workflow files on main while a publishing release run is in flight.** A run's token can't create a tag on the older commit it built once main's workflows have changed under it: rust's 1.99.1-mavericks.3 publish failed with a 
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
