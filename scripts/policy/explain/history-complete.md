# history-complete

State: planned migration; this entry does not claim portable enforcement.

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
