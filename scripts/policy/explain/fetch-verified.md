# fetch-verified

State: implemented for checksum-verified upstream and family release downloads.
Tier: operation.

The shared fetcher verifies every downloaded or cached archive against the
declared SHA-256 before publishing or extracting its bytes. A family release
fetch selects the checksum from one exact filename in the freshly retrieved
`SHA256SUMS`. Package fetching and product installation share that parser.
Missing, duplicate and malformed entries fail. Upstreams that provide only a
signature require the separate signer-identity proof.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:9 (129–144)

Binding: Preserve installed layout/minimum cmake and separate updaters. Standing update authority is controller-session/own-host/published-verified-release only, never subagent sudo or a bypass of higher execution permissions; revisit after a host-breaking update.

>   **Installing shipyard: cmake first, then the pkg.** Install the [cmake product](https://github.com/Mavergreen/cmake/releases)
>   at or above `components/cmake/version`; shipyard's preinstall refuses an absent or older product.
>   Download shipyard from the latest release
>   (`gh release download -R Mavergreen/shipyard --pattern '*.pkg'`) and install it. It is a family
>   product like any other (see "Install layout and identity"): one whole prefix at
>   `/usr/local/mavergreen/shipyard` — modules, scripts and launchers — whose
>   `shipyard-cmake`, `shipyard-ctest` and `shipyard-cpack` the `mavergreen` helper links into
>   `/usr/local/mavergreen/bin` (never the bare `cmake`/`ctest`/`cpack`: its manifest excludes them).
>   `/etc/paths.d/mavergreen` puts that directory on every *login* shell's `PATH`, so open a new
>   terminal after the first install. The pkg also installs a Sparkle updater that keeps it current,
>   and cmake has its own updater. CMake lives at `/usr/local/mavergreen/cmake`.
>   **Standing permission to update shipyard.** Every family session may install a published shipyard
>   release on its own host without asking the maintainer: the release's pkg, verified against that
>   release's `SHA256SUMS`, then `sudo -n installer -pkg … -target /` (on Linux, the release's Linux
>   archive, verified the same way). A subagent never does this, and never runs `sudo`; it asks the session
>   that dispatched it. Revisit when an install made under this permission breaks a host.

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

### shipyard-consume-its-facilities-never-hand-roll-them:39 (244–244)

Binding: Fetch pinned release package verified against its release SHA256SUMS, select registry-derived component identifier and extract freshly through portable pkg_read on 10.9/Linux.

> | `fetch_product_pkg.sh` | one component of a pinned Mavergreen release's `.pkg` (`librecaulk.a` out of Recaulk's, say), verified against that release's `SHA256SUMS`, picked by the identifier the registry gives its short name, extracted afresh through `pkg_read.sh`; runs on 10.9 and Linux | `pkgutil --expand-full` (absent on 10.9), or a per-repo copy of this fetch |

### renovate-automerge:22 (654–660)

Binding: Finding:  fetch-verified/derived-pins: verify family release assets against published SHA256SUMS, fail missing entry, ref alone updates; preferred for Mavergreen upstream.

> - **Verify against upstream's own published `SHA256SUMS`** for the pinned release. That vouches for a
>   version that does not exist yet, so Renovate only has to move the *ref*. container-tools does this
>   for the golang toolchain; swift-runtime does it for the swift-toolchain build environment. Prefer
>   this whenever the upstream is a Mavergreen repo — `publish-release.yml` regenerates
>   `SHA256SUMS` over everything it attaches, so the file is always there. Fail if the asset is **not
>   listed**, rather than passing an empty expectation to `shasum` — unverified must never look like a
>   pass.

### renovate-automerge:23 (661–662)

Binding: Finding:  signer-pinned/fetch-verified: signature plus stable signer identity when upstream lacks published checksums; do not conflate signature and digest.

> - **Verify by signature** where upstream publishes no checksums file: swift-toolchain checks the
>   swift.org `.pkg` against its **signer identity**, which is stable across releases.

### consuming-a-mavergreen-toolchain-auto-propagation:3 (2000–2002)

Binding: Finding: fetch-verified: fetch renamed golang assets prefix-tolerantly, prefer golang then go126, verify pinned release SHA256SUMS; scoped to that rename.

> - **Download the toolchain asset prefix-tolerantly.** golang's cross `.pkg` was renamed `go126-` →
>   `golang-` at 1.26.5-mavericks.1. Read the pinned release's `SHA256SUMS` and accept EITHER prefix (try
>   `golang-…`, fall back to `go126-…`) so a pin bump across the rename never 404s.

### verifying-the-fetched-upstream-deviation-axis:5 (2086–2086)

Binding: Finding: fetch-verified: verify fetched version against upstream published checksum where available.

> | a checksum feed/file | fetch that checksum, verify the download against it (frozen by the pinned version) | golang → go.dev `?mode=json` SHA256 |

### verifying-the-fetched-upstream-deviation-axis:9 (2091–2092)

Binding: Finding: fetch-verified: record resultant digest in SHA256SUMS even when signature is gate; do not maintain redundant hash when upstream publishes it.

> Record the resulting digest in `SHA256SUMS` for the record even when the gate is a signature. **Don't
> invent a hand-maintained pinned hash when upstream already publishes one** — that's a divergence to avoid.

### git-sources-a-10-9-build-fetches-the-commit-s-tarball-by-sha-256:2 (2124–2129)

Binding: Finding: source-tarball-pinned/fetch-verified: shared fetch verifies pinned SHA256, fail mismatch naming observed hash, replaces destination with fresh extraction and source stamp; --url prints canonical URL.

> A build that runs natively on 10.9 without the Command Line Tools has no git, so `clone_pinned.sh` is
> not available to it. It fetches **GitHub's tarball of the pinned commit** with
> **`scripts/fetch_pinned_source.sh REPO DIGEST SHA256 DEST`** (bats-tested): the tarball is cached,
> verified against the pinned SHA-256 (fail closed; a mismatch prints the SHA-256 it got), and DEST is
> replaced by a fresh extraction of it, with a `.mavergreen-source` stamp, so a build that patches the
> tree starts from upstream's bytes every time. `--url REPO DIGEST` prints the tarball's URL.

### sparkle-updater:7 (2189–2189)

Binding: Finding: updater-clang22/fetch-verified: Linux uses pinned verified linux-x86_64 archive.

>   - Linux: the pinned `linux-x86_64` archive, verified against the release's `SHA256SUMS`.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
