# self-upstream-date

State: implemented in the shared native date operation for direct and prepared release-version resolution. It reads UTC first-parent history and complete merged version tags. In a shared ingredient file, a commit that only moves literal assignments leaves the own-code date unchanged.

Existing or intended home: `scripts/self-upstream-version.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:7 (808–808)

Binding: Finding:  self-upstream-date: UTC own-code date monotonic against last tag, reset N=1 on new date else increment N for ingredient-only or old own-code date.

> | `self-upstream-date` | `YYYYMMDD.N` | `self-upstream-version.sh` | the date is the UTC day own code last changed, never before the last tag's, and N restarts at 1 with it; an ingredient-only release, or own code last changed on or before the last tag's date, keeps the tag's date with N+1 |

### versioning:9 (810–810)

Binding: Finding:  self-upstream-date/version-scheme: date-semver v0.0.YYYYMMDD.N derives same date logic with prefix.

> | `date-semver` | `v0.0.YYYYMMDD.N` (dimmit) | `self-upstream-version.sh --prefix v0.0.` | as `self-upstream-date` |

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
