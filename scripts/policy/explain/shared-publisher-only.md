# shared-publisher-only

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
- `publishing-a-release:1` (lines 1491–1491): ## Publishing a release
- `publishing-a-release:2` (lines 1493–1493): - **Publish with the shared workflow, never by hand.** A publish job is:
- `publishing-a-release:3` (lines 1494–1505): ```yaml publish: needs: [version-check, build] if: needs.build.outputs.publish == 'true' permissions: { contents: write } uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1 with: version: "${{ needs.build.outputs.version }}"
- `publishing-a-release:4` (lines 1506–1507): `publish-release.yml` re-derives the version at the commit it publishes and refuses a mismatch, or a version with no committed notes, before any upload.
- `publishing-a-release:5` (lines 1508–1510): - **A repo's FIRST EVER release needs a README a human has read.** `publish-release.yml` refuses it while the README still carries the generated marker line — plain visible prose under the heading, not an HTML comment, so it renders on the 
- `publishing-a-release:6` (lines 1511–1516): ```markdown # <project> **This README has not been read or edited by a human yet.** Until it has, this project cannot cut its first release. ```
- `publishing-a-release:7` (lines 1517–1535): A new repo ships that line; a human reads the README, makes it say what the project is, and deletes it. The gate keys on the substring `not been read or edited by a human`, so the wording around it is yours. Only the first release is gated 
- `publishing-a-release:8` (lines 1537–1541): - Put the assets **and** `RELEASE_NOTES.md` in that artifact. The workflow regenerates `SHA256SUMS` (so drop any local `shasum` step), uses the notes as the Release body, and **fails if the notes are missing or empty**. An empty body is not
- `publishing-a-release:9` (lines 1542–1547): - **A product with nothing to attach publishes its notes alone: `assets: none`.** A GitHub Action (mavericks-vm) is consumed by its tag, so a tarball of its tree only duplicates GitHub's own source downloads. `with: { ..., assets: none }` k
- `publishing-a-release:10` (lines 1548–1549): - It publishes with `action-gh-release` (`tag_name` + `target_commitish`), which mints the tag inline. The dispatch-cut repos need that: a `GITHUB_TOKEN`-pushed tag triggers nothing.
- `publishing-a-release:11` (lines 1550–1565): - **A failed upload must not strand a draft.** `action-gh-release` creates the release as a *draft*, uploads, and publishes (minting the tag) only once every upload succeeds — and it does not retry a failed upload. golang's `1.26.8-maverick
- `publishing-a-release:12` (lines 1566–1571): - **A repo that ships the tooling publishes itself with the commit under test, not with `@v1`.** shipyard's own `release.yml` reaches `publish-release.yml` and `scan-for-key.yml` by a local `uses:` path, and pins their inner checkout to the
- `an-existing-tag-refuses-the-publish:1` (lines 1573–1573): ### An existing tag refuses the publish
- `an-existing-tag-refuses-the-publish:2` (lines 1575–1578): Any existing tag refuses the publish, with no exception for the run's own tag. Two runs can derive the same version and both build it; the loser publishes nothing and re-dispatches, since the version is already baked into its pkg and appcas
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
