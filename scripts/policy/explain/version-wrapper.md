# version-wrapper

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
- `version-scaffolding-shared-wrapped:1` (lines 1473–1473): ## Version scaffolding (shared, wrapped)
- `version-scaffolding-shared-wrapped:2` (lines 1475–1478): - **`version.sh`, `lib.sh`, and `release-notes-file.sh` live in shipyard.** A repo carries only thin wrappers: `build/msc.sh` locates the installed scripts (`$SHIPYARD_SCRIPTS` → CMake user package registry → sibling checkout), and `build/v
- `version-scaffolding-shared-wrapped:3` (lines 1479–1480): - **`resolve-version.sh` stays the build-time reader of `VERSION`**, and `release.yml` writes `VERSION` from the tag `release-version.sh` derived, so every build job agrees with the gates.
- `version-scaffolding-shared-wrapped:4` (lines 1481–1482): - Wrapping rather than deleting keeps every call site working: `sh build/version.sh auto` on a dev box, the repo's own tests, `versions.sh`, and the release workflow.
- `version-scaffolding-shared-wrapped:5` (lines 1483–1486): - **`$MAVERICKS_ROOT` is the family-wide root variable** the shared logic reads. The wrapper sets it from its own location (a wrapper knows its repo definitively); `lib.sh` only defaults it, since it may be sourced where the root is already
- `version-scaffolding-shared-wrapped:6` (lines 1487–1487): - **Install shipyard before computing the version** in CI: the wrapper needs `$SHIPYARD_SCRIPTS`.
- `version-scaffolding-shared-wrapped:7` (lines 1488–1489): - If a repo's test copies `build/` into a temp dir, copy **all** of `build/*.sh`. Cherry-picking a named subset silently breaks a wrapper that sources `msc.sh` — it caught two repos.

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
