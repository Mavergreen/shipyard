# version-output-ignored

State: implemented checkout rule; adoption and prose retirement remain separate.

Contract: VERSION is a generated output and is explicitly ignored. This is separate from version-untracked, which only detects membership in the tracked source set.

Runner home: `scripts/policy/rules/checkout.sh`.

The tracked root `.gitignore` must contain an explicit `/VERSION` or `VERSION` line. Git evaluates the complete frozen file in a private repository with user/system configuration and other excludes disabled; a later negation fails. Missing declarations fail, unavailable or changed source blocks, and explicit non-product repositories are not applicable. A tracked `VERSION` still fails the separate `version-untracked` rule.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:19 (859–865)

Binding: Finding:  self-upstream-kind/version-derived/version-untracked/shared-publisher-only: own upstream file is own version with no datasource, release-version with full history, semver from notes kind, ignore VERSION, publish shared; port-only mechanics below do not apply. VERSION ignore policy is separate from the implemented tracked-membership verdict.

> Mechanics for a self-upstream repo: `UPSTREAM_VERSION` (if used) is the repo's OWN version, with no
> Renovate datasource — nothing external to track. There is **no `resolve-version.sh`** (it hardcodes
> `-mavericks.`), so `release.yml` takes its version from `release-version.sh` (`fetch-depth: 0`); a semver
> release's step is the `kind` its notes declare (see "Release notes"). `VERSION` stays a gitignored build product; the family-conventions
> gate still applies unchanged (committed `UPSTREAM_VERSION` + uncommitted `VERSION` passes it), and you
> still publish via `publish-release.yml@v1`. **Everything below — the two bump axes, `resolve-version.sh`,
> `build/version.sh`, the `-mavericks.N` suffix — is for the PORT case.**

### versioning:22 (874–878)

Binding: Finding:  version-untracked/version-wrapper: VERSION generated and ignored, never tracked; CMake uses mavericks_resolve_version through find_package, never reads VERSION directly. VERSION ignore policy is separate from the implemented tracked-membership verdict.

> - **`VERSION`** — `<upstream>-mavericks.N`, **a BUILD PRODUCT**: gitignored (`/VERSION`), written by
>   `resolve-version.sh`, never committed. `check-family-conventions.sh` fails a *tracked* one. In CMake
>   use `mavericks_resolve_version(MYVAR)` (from the package Config, so plain `find_package` is enough —
>   no `include(Mavericks)` needed) rather than `file(STRINGS VERSION …)`, which only ever worked because
>   four repos committed the file.

### new-project-checklist:4 (3821–3823)

Binding: Finding:  version-scheme/upstream-pin/version-untracked/working-files-private: declare version scheme, bare upstream pin, ignore /VERSION and private superpowers/idea.

> 3. `INGREDIENTS.md` `## Versioning` declaring the product's scheme (check 40; see "Versioning");
>    `UPSTREAM_VERSION` (bare); `/VERSION` in `.gitignore`, and `.superpowers/` and `.idea/` there too (check 27;
>    see "Where superpowers working files go").

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
