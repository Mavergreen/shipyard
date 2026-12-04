# source-digest-pinned

State: implemented for pinned Git clones. The entry point requires a full
commit digest in pinned mode, verifies the checked-out commit, and refuses a
cache whose tracked files have changed. The historical empty-digest migration
mode remains explicit. The portable tarball contract verifies the same commit
plus its archive checksum. CI checks that the tracked Renovate git-refs
configuration captures the ref and digest together.

Existing or intended home: `scripts/fetch_pinned_source.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:14 (173–177)

Binding: Use shared pinned fetch/clone helpers and offline FetchContent; the product cmake has no HTTPS downloader.

>   **The cmake product has no HTTPS downloader.** `file(DOWNLOAD https://…)` and HTTPS
>   `FetchContent` fail with "Unsupported protocol". Its [README](https://github.com/Mavergreen/cmake#readme)
>   documents the limit and offline FetchContent pattern. Fetch with `mavericks_fetch.sh`
>   (tarball, pinned SHA-256), `clone_pinned.sh` (git, pinned digest), or `fetch_pinned_source.sh`
>   (a commit's tarball, pinned SHA-256).

### shipyard-consume-its-facilities-never-hand-roll-them:34 (239–239)

Binding: Use shared fetch against pinned SHA-256 rather than ad hoc curl.

> | `mavericks_fetch` · `MavericksFetch` · `mavericks_fetch.sh` (`shipyard_fetch_pinned`, `shipyard_fetch_verified`) | fetches a tarball against a pinned SHA-256 | ad-hoc `curl` |

### shipyard-consume-its-facilities-never-hand-roll-them:36 (241–241)

Binding: Fetch a commit tarball with pinned digest and fresh extraction, without Git or curl-to-tar.

> | `fetch_pinned_source.sh` | a GitHub source at its pinned commit, as GitHub's tarball of it, verified by a pinned SHA-256 and extracted afresh: no git | `curl … \| tar` of an archive URL |

### verifying-the-fetched-upstream-deviation-axis:7 (2088–2088)

Binding: Finding: source-digest-pinned: clone uses pinned commit digest verified against checkout, not mutable tag only.

> | a git source we clone | pin the **commit digest** and verify the checkout against it | container-tools/tailscale/ed25519 → git-refs |

### verifying-the-fetched-upstream-deviation-axis:8 (2089–2089)

Binding: Finding: source-tarball-pinned/source-digest-pinned: no-CLT 10.9 native fetch pins commit plus SHA256 of GitHub commit tarball.

> | a git source a native 10.9 build fetches (no git there) | pin the commit digest **and** the SHA-256 of GitHub's tarball of that commit (`fetch_pinned_source.sh`) | swift → llvm-project, swift, swift-cmark |

### git-sources-digest-pin-don-t-tofu-and-don-t-hand-roll-the-clone:2 (2096–2100)

Binding: Finding: source-digest-pinned/shared-helper-only: use shipyard clone_pinned REPO REF DIGEST DEST, cache and fail closed unless exact commit; never vendor copy or trust tag alone.

> When you build from a **git clone** (not a checksummed tarball or a signed artifact), pin the **commit
> digest**, not just the tag — a git tag is mutable, so a tag-only pin trusts it not to move. Use the
> shared **`scripts/clone_pinned.sh REPO REF DIGEST DEST`** (bats-tested): it fetches the pinned source
> into a shared cache and fails closed unless the checkout is exactly `DIGEST` (moved/forced tag, MITM,
> wrong ref all bail). **Do not vendor your own `clone_pinned.sh`** — consume shipyard's.

### git-sources-digest-pin-don-t-tofu-and-don-t-hand-roll-the-clone:3 (2102–2103)

Binding: Finding: ingredient-tracked/source-digest-pinned: Renovate git-refs/currentDigest manager moves REF and DIGEST together in pin file.

> Renovate keeps `REF` + `DIGEST` in sync with a `git-refs`/`currentDigest` customManager, so a bump
> updates both and the pin auto-advances. The pin file carries both, e.g. `components/foo/version`:

### git-sources-digest-pin-don-t-tofu-and-don-t-hand-roll-the-clone:5 (2110–2115)

Binding: Finding: EXAMPLE manager JSON canonical same section :3; managerFilePatterns and currentValue/currentDigest capture same pin, not unrelated section.

> ```json
> { "customType": "regex",
>   "managerFilePatterns": ["/^components/[^/]+/version$/"],
>   "matchStrings": ["REPO=(?<packageName>\\S+?)\\.git\\s+REF=(?<currentValue>\\S+)\\s+DIGEST=(?<currentDigest>[0-9a-f]{40})"],
>   "datasourceTemplate": "git-refs" }
> ```

### git-sources-digest-pin-don-t-tofu-and-don-t-hand-roll-the-clone:6 (2117–2120)

Binding: Finding: source-digest-pinned: no separate hand-maintained built-output golden hash or manual bless for each cloned commit; commit digest is source pin, distinguish optional characterization proofs.

> There is deliberately **no separately-maintained artifact hash** (`golden.sha256`) and **no manual
> on-box "bless" step**: the commit digest *is* the reproducibility pin, Renovate bumps it, and a
> per-bump characterization/fingerprint of the *built* output only blocks merges without a shippability
> signal (see the auto-merge intent above — fix runtime regressions in `-mavericks.2`).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
