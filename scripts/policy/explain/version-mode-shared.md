# version-mode-shared

State: implemented in the shared native version-mode operation used by build callers and release planning. A true local-release request selects local mode only on a workflow dispatch. Version gates rederive under the supplied mode.

For an external port, `version.sh auto` derives `-mavericks.1` when the
upstream has no matching tags and otherwise keeps the largest existing N.
A manual dispatch with `local_release=true` uses `local` to derive N+1 for
the same upstream. The public version helper derives from the upstream pin
and tags. An edited generated `VERSION` does not select a release version.

Existing or intended home: `scripts/release-version.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### mavergreen-project-conventions:2 (8–12)

Binding: One upstream becomes a 10.9-compatible package with Sparkle through the shared helper/release shape. Linux or modern-Mac CI builds exclude a 10.9 build runner; local developer builds remain first-class.

> Mavergreen repos (`github.com/Mavergreen/*`, checked out as `mavergreen-*`) each build one upstream thing into a **Mac OS X 10.9
> (Mavericks)**-compatible `.pkg` with a **Sparkle** auto-updater, on a Linux or modern-Mac runner,
> with **no 10.9 build runner anywhere**. They share a CMake/Renovate helper (`Mavergreen/shipyard`)
> and a common release/versioning shape. This skill is the family's conventions plus the judgment calls
> that copying one repo can't teach.

### versioning:6 (807–807)

Binding: Finding:  version-scheme/version-mode-shared: port upstream-mavericks.N, reset N=1 on upstream bump, auto retains N, local dispatch max N+1.

> | `port` | `<upstream>-mavericks.N` | `version.sh` in the mode the release uses, via `release-version.sh` | N resets to 1 when the upstream moves; `auto` keeps the current N, `local` (a `local_release` dispatch) cuts max N+1 |

### versioning:20 (867–870)

Binding: Finding:  version-mode-shared: external upstream bump resets N=1; local dispatch packaging bump N+1, never hand-edit VERSION.

> **Two independent bump axes.** The **upstream component** moves when upstream releases: Renovate edits
> `UPSTREAM_VERSION`, and `version.sh auto` cuts `<new>-mavericks.1` (N resets to 1). The **`-mavericks.N`
> suffix** moves for a packaging-only re-release (recipe/patch/updater/CA change, upstream unchanged): via
> `workflow_dispatch local_release=true`, which cuts N+1. Never hand-edit `VERSION` for either — it's computed.

### versioning:24 (882–886)

Binding: Finding:  version-mode-shared: release-mode derives event repackage once, all jobs resolving versions use same mode; avoid serializing independent builds merely to share decision.

> - **`scripts/release-mode.sh`** — answers "is this run a repackage?" once, from the event. Every job
>   that resolves a version must use it. container-tools built one `.pkg` from two jobs that disagreed —
>   `build-macos` resolved `-mavericks.15`, `build-iso` resolved `.14`, same run, same commit — because
>   a parallel job has no way to know a repackage is in progress. Making one job `needs:` the other fixes
>   it by serialising builds that have no reason to wait; a shared decision does not.

### versioning:27 (893–896)

Binding: Finding: version-mode-shared/version-wrapper: exact auto/local N and RELEASE algorithm, upstream changes reset N, output FULL/TAG/RELEASE; copy shared wrapper verbatim.

> - **`build/version.sh <auto|local>`** computes the full version + release decision (copy verbatim):
>   `auto` → N=1/`RELEASE=yes` for a new upstream (no tag yet), else current N/`RELEASE=no`;
>   `local` → N=max+1/`RELEASE=yes` (a packaging-only repackage). N resets to 1 whenever `UPSTREAM_VERSION`
>   changes. Emits `FULL=`/`TAG=`/`RELEASE=` lines.

### release-workflow:14 (1048–1050)

Binding: Finding:  publish-eligible/version-mode-shared: version step computes version and rel; force rel=no except main push or explicit dispatch, output full/tag/release; reconcile later release-version shared derivation.

> - A **`ver` step** (id `ver`) runs `version.sh auto|local`, then **forces `rel=no` unless this run is a
>   push to `refs/heads/main` or an explicit `workflow_dispatch`** (so PRs and non-main-branch pushes never
>   publish); writes `VERSION`; sets outputs `full`/`tag`/`release`.

### consuming-a-mavergreen-toolchain-auto-propagation:8 (2034–2039)

Binding: Finding: version-mode-shared/history-complete: committed VERSION legacy repo derives next repackage N from highest matching tags with full history, never stale VERSION or commit-back; reconcile with version-untracked migration.

> - **In a committed-`VERSION` repo, derive the repackage's N from TAGS, not from `VERSION`.** A
>   dispatch-cut version is published without being committed back (the tag is minted by
>   `action-gh-release` via `tag_name` + `target_commitish`), so reading N from the file recomputes the
>   same N+1 on the next ingredient bump and **overwrites that release** instead of cutting the next one.
>   Take the highest existing `<upstream>-mavericks.*` tag (needs `fetch-depth: 0`) — idempotent, no
>   commit-back. Repos deriving from tags already (`version.sh local`) are fine by construction.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
