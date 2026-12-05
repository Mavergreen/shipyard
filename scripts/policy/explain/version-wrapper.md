# version-wrapper

State: implemented for tracked checkout entrypoints and authored CMake source.

The checkout check verifies that a tracked root `build/version.sh` binds its own
checkout, loads the shared locator, and delegates with the caller's complete
argument list. It verifies a tracked root-pin hook before accepting the wrapper's
required derivation prelude. It inspects CMake consumers for calls to the shared resolver and
direct reads of the generated version file, including literal path aliases. Shipyard’s package provider separately binds
its own bootstrap VERSION read and the implementation of the shared resolver.
Unsupported source before a delegation or an unresolved VERSION path blocks.

The version operations separately verify reuse of generated VERSION and the
shared release algorithms. Workflow operation ordering is recorded by the
workflow contracts.

Existing or intended home: `scripts/release-version.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:22 (874–878)

Binding: Finding:  version-untracked/version-wrapper: VERSION generated and ignored, never tracked; CMake uses mavericks_resolve_version through find_package, never reads VERSION directly. VERSION ignore policy is separate from the implemented tracked-membership verdict.

> - **`VERSION`** — `<upstream>-mavericks.N`, **a BUILD PRODUCT**: gitignored (`/VERSION`), written by
>   `resolve-version.sh`, never committed. `check-family-conventions.sh` fails a *tracked* one. In CMake
>   use `mavericks_resolve_version(MYVAR)` (from the package Config, so plain `find_package` is enough —
>   no `include(Mavericks)` needed) rather than `file(STRINGS VERSION …)`, which only ever worked because
>   four repos committed the file.

### versioning:23 (879–881)

Binding: Finding:  version-wrapper: resolve-version reuses existing VERSION or derives+writes one so job artifacts agree, empty VERSION fails closed; build-time seam distinct from release-version source.

> - **`scripts/resolve-version.sh [auto|local]`** — the one way to learn the version at build time. It
>   reuses an existing `VERSION` so **every job in one run agrees**, and derives+writes one otherwise.
>   An empty `VERSION` fails loudly: artifacts named `-mavericks.` with nothing in front look almost right.

### versioning:27 (893–896)

Binding: Finding: version-mode-shared/version-wrapper: exact auto/local N and RELEASE algorithm, upstream changes reset N, output FULL/TAG/RELEASE; copy shared wrapper verbatim.

> - **`build/version.sh <auto|local>`** computes the full version + release decision (copy verbatim):
>   `auto` → N=1/`RELEASE=yes` for a new upstream (no tag yet), else current N/`RELEASE=no`;
>   `local` → N=max+1/`RELEASE=yes` (a packaging-only repackage). N resets to 1 whenever `UPSTREAM_VERSION`
>   changes. Emits `FULL=`/`TAG=`/`RELEASE=` lines.

### versioning:28 (897–899)

Binding: Finding: root-derived/version-wrapper: scripts derive REPO_ROOT and source lib.sh; versions.sh reads upstream pin and falls back to version.sh auto if VERSION absent.

> - Scripts derive `REPO_ROOT` themselves and source `lib.sh`; `versions.sh` reads `GO_VERSION`-equivalent
>   from `UPSTREAM_VERSION` and falls back to `version.sh auto` when `VERSION` is absent (so a fresh checkout
>   builds without a committed `VERSION`).

### version-scaffolding-shared-wrapped:2 (1490–1493)

Binding: Finding: version-wrapper/msc-template: shared implementations, thin repo wrappers and product noun only local; RULING current byte-identical msc template and launcher discovery supersede stale CMake user registry discovery; current direct generator replaces old notes wrapper for new workflow callers only, wrapper retained for compatibility/tests. Adjudication: Use the current byte-identical msc launcher discovery, not the retired CMake user registry. Keep version wrappers; new workflow notes callers invoke the generator directly, retaining the old notes wrapper for compatibility only.

> - **`version.sh`, `lib.sh`, and `release-notes-file.sh` live in shipyard.** A repo carries only
>   thin wrappers: `build/msc.sh` locates the installed scripts (`$SHIPYARD_SCRIPTS` → CMake user package
>   registry → sibling checkout), and `build/version.sh` / `build/release-notes-file.sh` exec the shared
>   implementation. Only the product name passed to the notes builder is genuinely per-repo.

### version-scaffolding-shared-wrapped:3 (1494–1495)

Binding: Finding: version-wrapper/version-derived: release workflow writes derived tag VERSION; resolve-version reads build-time value for agreement.

> - **`resolve-version.sh` stays the build-time reader of `VERSION`**, and `release.yml` writes `VERSION`
>   from the tag `release-version.sh` derived, so every build job agrees with the gates.

### version-scaffolding-shared-wrapped:4 (1496–1497)

Binding: Finding: version-wrapper: maintain existing developer/tests/versions/workflow call sites through wrappers, not deleting them.

> - Wrapping rather than deleting keeps every call site working: `sh build/version.sh auto` on a dev
>   box, the repo's own tests, `versions.sh`, and the release workflow.

### version-scaffolding-shared-wrapped:6 (1502–1502)

Binding: Finding: shipyard-install/version-wrapper: CI installs shipyard before wrapper computes version.

> - **Install shipyard before computing the version** in CI: the wrapper needs `$SHIPYARD_SCRIPTS`.

### new-project-checklist:5 (3824–3826)

Binding: Finding:  version-wrapper/notes-generator-only: build lib/version wrappers from shared family pattern, direct generator in release workflow; no new legacy release-notes-file wrapper.

> 4. `build/lib.sh` (`upstream_version()`), `build/version.sh` — copy from golang; call
>    `$SHIPYARD_SCRIPTS/release-notes.sh` directly from `release.yml` (see Release notes, above) — do not
>    copy `build/release-notes-file.sh`, which is legacy with zero product callers.

Run `shipyard-check --root .` to check the authored entrypoints.
