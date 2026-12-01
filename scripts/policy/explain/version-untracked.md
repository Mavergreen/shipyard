# version-untracked

State: implemented in the portable checkout slice. Existing gates remain active.

Existing or intended home: `scripts/release-version.sh`. Tier: checkout.

Source obligations (frozen skill at 49620af0):

- `versioning:20` (lines 861–864): **Two independent bump axes.** The **upstream component** moves when upstream releases: Renovate edits `UPSTREAM_VERSION`, and `version.sh auto` cuts `<new>-mavericks.1` (N resets to 1). The **`-mavericks.N` suffix** moves for a packaging-o
- `versioning:21` (lines 866–867): - **`UPSTREAM_VERSION`** — committed, bare (`1.4.2`, no `v`), Renovate-edits it. Read by `build/lib.sh`'s `upstream_version()`.
- `versioning:22` (lines 868–872): - **`VERSION`** — `<upstream>-mavericks.N`, **a BUILD PRODUCT**: gitignored (`/VERSION`), written by `resolve-version.sh`, never committed. `check-family-conventions.sh` fails a *tracked* one. In CMake use `mavericks_resolve_version(MYVAR)`
- `versioning:23` (lines 873–875): - **`scripts/resolve-version.sh [auto|local]`** — the one way to learn the version at build time. It reuses an existing `VERSION` so **every job in one run agrees**, and derives+writes one otherwise. An empty `VERSION` fails loudly: artifac
- `versioning:24` (lines 876–880): - **`scripts/release-mode.sh`** — answers "is this run a repackage?" once, from the event. Every job that resolves a version must use it. container-tools built one `.pkg` from two jobs that disagreed — `build-macos` resolved `-mavericks.15`
- `versioning:25` (lines 881–882): - **Any job that resolves a version needs `fetch-depth: 0`** — N comes from the tags. Without them CI labels every build `-mavericks.1` and hides what it is really building.
- `versioning:26` (lines 883–886): - **Where the upstream comes from a pin rather than a committed file**, the repo has `build/derive-upstream-version.sh` or `scripts/derive-upstream-version.sh` writing `UPSTREAM_VERSION` (ed25519: the pinned commit's date; tailscale: upstre
- `versioning:27` (lines 887–890): - **`build/version.sh <auto|local>`** computes the full version + release decision (copy verbatim): `auto` → N=1/`RELEASE=yes` for a new upstream (no tag yet), else current N/`RELEASE=no`; `local` → N=max+1/`RELEASE=yes` (a packaging-only r
- `versioning:28` (lines 891–893): - Scripts derive `REPO_ROOT` themselves and source `lib.sh`; `versions.sh` reads `GO_VERSION`-equivalent from `UPSTREAM_VERSION` and falls back to `version.sh auto` when `VERSION` is absent (so a fresh checkout builds without a committed `V
- `versioning:29` (lines 894–897): - **Repackage ownership can be declared by KEY, not just by path**: `own-upstream-paths: "pins.env:SWIFT_VERSION"`. Use it when a repo keeps its own-upstream pin and its ingredient pins in one file — declaring the whole file own-upstream sk
- `versioning:30` (lines 898–899): - **A test that encodes the upstream version MUST read it from `UPSTREAM_VERSION`, never hardcode** — a hardcoded version fails its own CI on the next Renovate bump and blocks the automerge.
- `versioning:31` (lines 900–902): - **When upstream ships several concurrently-supported lines** users want independently (Go minors, Node majors), each line is its own REPO — never a track folded into one `UPSTREAM_VERSION`, and never a `lines/` directory either. See the n
- `family-conventions-checked-not-just-written-down:12` (lines 3365–3365): | **7.** `VERSION` is **not committed** (an untracked one is fine — it's a build product) | The committed copy drifts: container-tools built `-mavericks.14` from a file saying `.2`, which also made its tag path (`tag == VERSION`) impossible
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
