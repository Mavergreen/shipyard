# script-location

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `.github/workflows/release.yml`. Tier: workflow.

Source obligations (frozen skill at 49620af0):

- `shipyard-consume-its-facilities-never-hand-roll-them:16` (lines 177–188): - `@v1` is the **moving major tag**; Renovate's native github-actions manager tracks it — **no custom manager, no SHA pin, no marker comment** for it. It moves **automatically**: shipyard's `release.yml` runs on every push to `main`, derive
- `shipyard-consume-its-facilities-never-hand-roll-them:17` (lines 189–196): - **After `install@v1`, use `$SHIPYARD_SCRIPTS`** — the action exports the installed scripts dir. **Everywhere else, source `msc.sh`**: copy `$SHIPYARD_SCRIPTS/templates/msc.sh` to your repo's `build/msc.sh` and `. build/msc.sh`. It honours
- `shipyard-consume-its-facilities-never-hand-roll-them:18` (lines 197–197): - Reuse a sibling checkout of shipyard locally; don't duplicate its logic.
- `version-scaffolding-shared-wrapped:1` (lines 1473–1473): ## Version scaffolding (shared, wrapped)
- `version-scaffolding-shared-wrapped:2` (lines 1475–1478): - **`version.sh`, `lib.sh`, and `release-notes-file.sh` live in shipyard.** A repo carries only thin wrappers: `build/msc.sh` locates the installed scripts (`$SHIPYARD_SCRIPTS` → CMake user package registry → sibling checkout), and `build/v
- `version-scaffolding-shared-wrapped:3` (lines 1479–1480): - **`resolve-version.sh` stays the build-time reader of `VERSION`**, and `release.yml` writes `VERSION` from the tag `release-version.sh` derived, so every build job agrees with the gates.
- `version-scaffolding-shared-wrapped:4` (lines 1481–1482): - Wrapping rather than deleting keeps every call site working: `sh build/version.sh auto` on a dev box, the repo's own tests, `versions.sh`, and the release workflow.
- `version-scaffolding-shared-wrapped:5` (lines 1483–1486): - **`$MAVERICKS_ROOT` is the family-wide root variable** the shared logic reads. The wrapper sets it from its own location (a wrapper knows its repo definitively); `lib.sh` only defaults it, since it may be sourced where the root is already
- `version-scaffolding-shared-wrapped:6` (lines 1487–1487): - **Install shipyard before computing the version** in CI: the wrapper needs `$SHIPYARD_SCRIPTS`.
- `version-scaffolding-shared-wrapped:7` (lines 1488–1489): - If a repo's test copies `build/` into a temp dir, copy **all** of `build/*.sh`. Cherry-picking a named subset silently breaks a wrapper that sources `msc.sh` — it caught two repos.

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
