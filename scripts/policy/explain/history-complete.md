# history-complete

State: implemented for direct authored workflow version and notes calls
using the shared scripts and the conventional product version wrapper. The
native source gate binds the command's work directory and root argument to
an earlier checkout of the same path with literal `fetch-depth: 0`. The
tooling checkout and the version source are measured independently. Opaque roots and
conditional checkout proof block when the direct calls are recognized.
The version authority still checks the history of the checkout it actually
reads at runtime.

The ordinary family gate also checks the canonical release workflow. Its
scoped check rejects default or positive depth when an active direct version
or notes read is the first substantive command after its source checkout.
An intervening literal checkout to a disjoint helper path preserves that
observation. For other job layouts, the strict source check and version
runtime retain their existing evidence requirements.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:17 (841–856)

Binding: Finding:  self-upstream-date: own-code UTC date, monotonic and .N always; full git history, exact listed exclusions and path:KEY diff-only rule, git pathspec glob semantics; UPSTREAM_VERSION contributes state digest but not date; declared state/dispatch controls publish. Split classification, date and release triggers.

> - **date-based `YYYYMMDD.N`** (porthole, longboat) — the family's date form but *without*
>   `-mavericks`, precisely because it is not a port. The date is the UTC day the repo's own code last
>   changed, never earlier than the last release tag's: a release carrying an own-code change takes
>   that day and starts again at `.1`; an ingredient-only release keeps the date and takes `.N+1`. `.N`
>   is never omitted. `$SHIPYARD_SCRIPTS/self-upstream-version.sh` derives it from git history
>   (`fetch-depth: 0`). Own code is every path but `UPSTREAM_VERSION`, `components/*/version`,
>   `ingredients/**`, `.github/**`, `tests/**`, `release-notes/**`, top-level `*.md`, each file
>   `## Declared state` names, each ingredient pin (`ingredient-pins.sh`, below; a `path:KEY` pin file only
>   where its diff moves literal `KEY=VALUE` lines alone), and each `## Conformance deviations` entry
>   `- pin:<glob>: <reason>` or `- self-upstream-exclude:<glob>: <reason>` (a git pathspec glob: `*`
>   stays in one directory, `**/` spans any). It sets the version only; publishing
>   is unchanged — declared state or a `workflow_dispatch`, which is how own code ships on purpose.
>   `UPSTREAM_VERSION` stays the declared `upstream` entry but is no longer read for the date: editing
>   it changes the digest, so it cuts a release by itself, the other lever besides a dispatch. Under
>   this rule a version says whether our code moved (container-tools shipped 37 releases
>   as `20260727-mavericks.N`, 21 of them its own code, two of them breaking, all under one date);

### versioning:19 (859–865)

Binding: Finding:  self-upstream-kind/version-derived/version-untracked/shared-publisher-only: own upstream file is own version with no datasource, release-version with full history, semver from notes kind, ignore VERSION, publish shared; port-only mechanics below do not apply. VERSION ignore policy is separate from the implemented tracked-membership verdict.

> Mechanics for a self-upstream repo: `UPSTREAM_VERSION` (if used) is the repo's OWN version, with no
> Renovate datasource — nothing external to track. There is **no `resolve-version.sh`** (it hardcodes
> `-mavericks.`), so `release.yml` takes its version from `release-version.sh` (`fetch-depth: 0`); a semver
> release's step is the `kind` its notes declare (see "Release notes"). `VERSION` stays a gitignored build product; the family-conventions
> gate still applies unchanged (committed `UPSTREAM_VERSION` + uncommitted `VERSION` passes it), and you
> still publish via `publish-release.yml@v1`. **Everything below — the two bump axes, `resolve-version.sh`,
> `build/version.sh`, the `-mavericks.N` suffix — is for the PORT case.**

### versioning:25 (887–888)

Binding: Finding: history-complete: every version-resolving job fetches full tag history (fetch-depth 0), not only publishing.

> - **Any job that resolves a version needs `fetch-depth: 0`** — N comes from the tags. Without them CI
>   labels every build `-mavericks.1` and hides what it is really building.

### release-workflow:13 (1047–1047)

Binding: Finding:  history-complete: release checkout fetch-depth 0 for tags.

> - `checkout` with `fetch-depth: 0` (version.sh counts tags).

### linux-gate-first:3 (1151–1173)

Binding: Finding: EXAMPLE ver/conventions/build YAML illustrates linux-gate-first:2; additionally checkout credentials false and full history; no literal job name mandatory if semantics hold.

> ```yaml
>   ver:
>     runs-on: ubuntu-latest
>     outputs:
>       version: ${{ steps.ver.outputs.full }}
>       publish: ${{ steps.ver.outputs.release }}
>     steps:
>       - uses: actions/checkout@v7
>         with: { fetch-depth: 0, persist-credentials: false }
>       - uses: Mavergreen/shipyard/.github/actions/install@v1
>       - id: ver
>         run: <the repo's version + publish decision, as before>
>       - run: |
>           sh "$SHIPYARD_SCRIPTS/release-notes.sh" --tag "${{ steps.ver.outputs.full }}" \
>             --version "${{ steps.ver.outputs.full }}" --product <Product> --min-os 10.9.5 \
>             --out "$RUNNER_TEMP/RELEASE_NOTES.md"
>       - run: sh "$SHIPYARD_SCRIPTS/check-ingredient-pins.sh"
>   conventions:
>     uses: Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1
>   build:
>     needs: [ver, conventions]
>     runs-on: macos-26
> ```

### a-rust-product-builds-on-linux:3 (1194–1211)

Binding: Finding: EXAMPLE Rust CI YAML illustrates :2 plus history-complete, shipyard-install, build-outside-source and package gates; specific runner timeout is example unless separately required.

> ```yaml
>   build:
>     runs-on: ubuntu-latest
>     timeout-minutes: 60
>     steps:
>       - uses: actions/checkout@v7
>         with: { fetch-depth: 0, persist-credentials: false }
>       - uses: Mavergreen/shipyard/.github/actions/install@v1
>       - name: Build out of tree
>         run: echo "MAVERICKS_BUILD_ROOT=$RUNNER_TEMP/mm-build" >> "$GITHUB_ENV"
>       - name: The 10.9 cargo environment (pinned rust, clang22, SDK)
>         run: sh "$SHIPYARD_SCRIPTS/cargo-env.sh" components/rust >> "$GITHUB_ENV"
>       - name: Build and gate
>         run: sh build/build.sh
>       - name: Package
>         run: sh build/package.sh
>       # ... tests, notes, feed, artifact conformance and upload, unchanged ...
> ```

### a-new-upstream-links-upstream-s-own-notes:4 (1955–1959)

Binding: Finding: upstream-notes-due/history-complete: new upstream only based on other same-upstream tags; repackage none. RULING standalone upstream-notes mode warns on unavailable tags, whereas current generator --url-only treats inability to decide as fatal; preserve mode scope. Adjudication: Tag-list uncertainty warns only in legacy standalone section mode and blocks the current generator mode; no false new-upstream claim in either mode.

> - **Only for a NEW upstream.** `upstream-notes.sh` links when no *other* `<upstream>-mavericks.*` tag
>   exists, so a repackage gets nothing. It decides from the tags rather than the previous release,
>   because with parallel lines the previous release can be another line's. A shallow clone or a repo
>   whose tags it cannot list gets no section and a warning — never a false "new" — so the notes job
>   needs `fetch-depth: 0`.

### consuming-a-mavergreen-toolchain-auto-propagation:8 (2034–2039)

Binding: Finding: version-mode-shared/history-complete: committed VERSION legacy repo derives next repackage N from highest matching tags with full history, never stale VERSION or commit-back; reconcile with version-untracked migration.

> - **In a committed-`VERSION` repo, derive the repackage's N from TAGS, not from `VERSION`.** A
>   dispatch-cut version is published without being committed back (the tag is minted by
>   `action-gh-release` via `tag_name` + `target_commitish`), so reading N from the file recomputes the
>   same N+1 on the next ingredient bump and **overwrites that release** instead of cutting the next one.
>   Take the highest existing `<upstream>-mavericks.*` tag (needs `fetch-depth: 0`) — idempotent, no
>   commit-back. Repos deriving from tags already (`version.sh local`) are fine by construction.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
