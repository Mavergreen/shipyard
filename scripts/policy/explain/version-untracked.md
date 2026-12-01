# version-untracked

State: implemented in the portable checkout slice. Existing gates remain active.

Existing or intended home: `scripts/release-version.sh`. Tier: checkout.

Contract: Refuse VERSION in the tracked source set. VERSION ignore policy and build-time generation are separate contracts.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:19 (853–859)

Binding: Finding:  self-upstream-kind/version-derived/version-untracked/shared-publisher-only: own upstream file is own version with no datasource, release-version with full history, semver from notes kind, ignore VERSION, publish shared; port-only mechanics below do not apply. VERSION ignore policy is separate from the implemented tracked-membership verdict.

> Mechanics for a self-upstream repo: `UPSTREAM_VERSION` (if used) is the repo's OWN version, with no
> Renovate datasource — nothing external to track. There is **no `resolve-version.sh`** (it hardcodes
> `-mavericks.`), so `release.yml` takes its version from `release-version.sh` (`fetch-depth: 0`); a semver
> release's step is the `kind` its notes declare (see "Release notes"). `VERSION` stays a gitignored build product; the family-conventions
> gate still applies unchanged (committed `UPSTREAM_VERSION` + uncommitted `VERSION` passes it), and you
> still publish via `publish-release.yml@v1`. **Everything below — the two bump axes, `resolve-version.sh`,
> `build/version.sh`, the `-mavericks.N` suffix — is for the PORT case.**

### versioning:22 (868–872)

Binding: Finding:  version-untracked/version-wrapper: VERSION generated and ignored, never tracked; CMake uses mavericks_resolve_version through find_package, never reads VERSION directly. VERSION ignore policy is separate from the implemented tracked-membership verdict.

> - **`VERSION`** — `<upstream>-mavericks.N`, **a BUILD PRODUCT**: gitignored (`/VERSION`), written by
>   `resolve-version.sh`, never committed. `check-family-conventions.sh` fails a *tracked* one. In CMake
>   use `mavericks_resolve_version(MYVAR)` (from the package Config, so plain `find_package` is enough —
>   no `include(Mavericks)` needed) rather than `file(STRINGS VERSION …)`, which only ever worked because
>   four repos committed the file.

### consuming-a-mavergreen-toolchain-auto-propagation:8 (2019–2024)

Binding: Finding: version-mode-shared/history-complete: committed VERSION legacy repo derives next repackage N from highest matching tags with full history, never stale VERSION or commit-back; reconcile with version-untracked migration.

> - **In a committed-`VERSION` repo, derive the repackage's N from TAGS, not from `VERSION`.** A
>   dispatch-cut version is published without being committed back (the tag is minted by
>   `action-gh-release` via `tag_name` + `target_commitish`), so reading N from the file recomputes the
>   same N+1 on the next ingredient bump and **overwrites that release** instead of cutting the next one.
>   Take the highest existing `<upstream>-mavericks.*` tag (needs `fetch-depth: 0`) — idempotent, no
>   commit-back. Repos deriving from tags already (`version.sh local`) are fine by construction.

### family-conventions-checked-not-just-written-down:12 (3365–3365)

Binding: Finding:  version-untracked: check7 forbids committed VERSION, untracked allowed.

> | **7.** `VERSION` is **not committed** (an untracked one is fine — it's a build product) | The committed copy drifts: container-tools built `-mavericks.14` from a file saying `.2`, which also made its tag path (`tag == VERSION`) impossible to satisfy |

### new-project-checklist:4 (3760–3762)

Binding: Finding:  version-scheme/upstream-pin/version-untracked/working-files-private: declare version scheme, bare upstream pin, ignore /VERSION and private superpowers/idea.

> 3. `INGREDIENTS.md` `## Versioning` declaring the product's scheme (check 40; see "Versioning");
>    `UPSTREAM_VERSION` (bare); `/VERSION` in `.gitignore`, and `.superpowers/` and `.idea/` there too (check 27;
>    see "Where superpowers working files go").

### common-mistakes:8 (3931–3931)

Binding: VERSION is untracked/generated and a build must not assume it already exists.

> - Committing `VERSION`, or building assuming it exists → it's gitignored/workflow-written.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
