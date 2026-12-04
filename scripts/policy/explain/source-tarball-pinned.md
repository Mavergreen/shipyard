# source-tarball-pinned

State: implemented at the shared source tarball fetch boundary.

The fetcher requires a GitHub repository, a full commit digest and a separate
SHA-256 pin for the archive. It checks cached and downloaded bytes, extracts a
fresh tree with the expected root, and writes the source marker before exposing
the result. The local fixture covers URL lookup, mismatched archive bytes,
fresh extraction from a cached archive and refusal of conflicting markers.
The release-archive mode records the named release identity in its own marker
format.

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

### shipyard-consume-its-facilities-never-hand-roll-them:36 (241–241)

Binding: Fetch a commit tarball with pinned digest and fresh extraction, without Git or curl-to-tar.

> | `fetch_pinned_source.sh` | a GitHub source at its pinned commit, as GitHub's tarball of it, verified by a pinned SHA-256 and extracted afresh: no git | `curl … \| tar` of an archive URL |

### the-build-must-also-run-natively-on-10-9:7 (380–387)

Binding: Finding:  no-clt-native/source-tarball-pinned: no git or Xcode stubs absent CLT; pinned source tarballs and clang22 llvm readers. objc-send-proof: strict analyzer fetched/built from verified pins and unavailable prereq fails exit 4, never skip; preserve opt-in and explicit tool overrides.

> - **No git, and none of Xcode's tools, unless the Command Line Tools are installed.** 10.9's own
>   `/usr/bin/git`, `otool`, `lipo`, `nm`, `strings`, `ar`, `libtool`, `ranlib`, `install_name_tool`,
>   `make` and `clang` are stubs that need them (Xcode 6.2's, which takes an Apple ID to download). A
>   native build that must not need them fetches its sources with `fetch_pinned_source.sh`, and reads
>   Mach-O with mavericks-clang-22's `llvm-otool`, `llvm-lipo`, `llvm-nm` and `llvm-strings` (the compat
>   guard takes them as `OTOOL`, `LIPO`, `NM` and `STRINGS`). Opted in (`MAVERGREEN_OBJC_STRICT=1`), the guard's Objective-C analyzer is built on first use with the pinned mavericks-clang-22 package (fetched and verified, never installed) and Drydock's pinned, SHA-256-verified commit tarball, so a guarded native build needs neither git nor the Command Line Tools; a prerequisite it cannot fetch or verify makes the guard fail (exit 4), never skip. The OS itself has `curl` (7.30, TLS that
>   reaches GitHub), `tar` (bsdtar 2.8.3, which reads `.tar.gz` and `.tar.xz`), `patch`, `shasum` and
>   `python` 2.7.

### verifying-the-fetched-upstream-deviation-axis:8 (2089–2089)

Binding: Finding: source-tarball-pinned/source-digest-pinned: no-CLT 10.9 native fetch pins commit plus SHA256 of GitHub commit tarball.

> | a git source a native 10.9 build fetches (no git there) | pin the commit digest **and** the SHA-256 of GitHub's tarball of that commit (`fetch_pinned_source.sh`) | swift → llvm-project, swift, swift-cmark |

### git-sources-a-10-9-build-fetches-the-commit-s-tarball-by-sha-256:2 (2124–2129)

Binding: Finding: source-tarball-pinned/fetch-verified: shared fetch verifies pinned SHA256, fail mismatch naming observed hash, replaces destination with fresh extraction and source stamp; --url prints canonical URL.

> A build that runs natively on 10.9 without the Command Line Tools has no git, so `clone_pinned.sh` is
> not available to it. It fetches **GitHub's tarball of the pinned commit** with
> **`scripts/fetch_pinned_source.sh REPO DIGEST SHA256 DEST`** (bats-tested): the tarball is cached,
> verified against the pinned SHA-256 (fail closed; a mismatch prints the SHA-256 it got), and DEST is
> replaced by a fresh extraction of it, with a `.mavergreen-source` stamp, so a build that patches the
> tree starts from upstream's bytes every time. `--url REPO DIGEST` prints the tarball's URL.

### git-sources-a-10-9-build-fetches-the-commit-s-tarball-by-sha-256:3 (2131–2146)

Binding: Finding: pin-bot-token-separated/source-tarball-pinned: bot verifies tarball equals commit tree on Renovate branch in read-only job, separate job writes checked hash using token and dispatches required branch build; gitIgnoredAuthors keeps bot commit; source bytes never run next to write token, build permissions separate; mismatch fails.

> The SHA-256 is the one hash here Renovate cannot move: it moves the commit, and the repo carries a script
> that writes the hash after checking, with git where git is, that the tarball holds exactly the commit's
> tree (swift's `scripts/pin-source-tarballs.sh`). A bot runs it on the bump's own branch, so the bump still
> merges on green: swift's `.github/workflows/pins-bot.yml`, on pushes to `renovate/**`. Its first job, with
> `contents: read` only, fetches the tarballs and computes and checks the pins: upstream's bytes are read
> there, never run, and never beside a token that can write. Its second job, which touches no upstream
> byte, writes the checked values, commits them with `GITHUB_TOKEN` and pushes to the branch. (That rule
> is about the bot's own two jobs. The build it starts, below, runs with `release.yml`'s own permissions,
> as every push to the branch already does: swift's grants `contents: write` workflow-wide and its
> checkouts keep the token. Narrowing that is `release.yml`'s own work, not the bot's.) A
> `GITHUB_TOKEN` push starts no workflow, so that job then **dispatches** `release.yml` on the branch
> (`workflow_dispatch` is `GITHUB_TOKEN`-triggerable, as the repackage path above relies on), and that
> run's `build` is the required check on the new head; `gitIgnoredAuthors` in the repo's Renovate config
> keeps the bot's commit from marking the branch as someone else's. Until the bot has run, the build fails
> at the fetch, naming the pin. GitHub's generated archives have been byte-stable (the same SHA-256 from
> 10.9's curl and a modern Mac's); if they ever change, the fetch fails rather than build other bytes.
