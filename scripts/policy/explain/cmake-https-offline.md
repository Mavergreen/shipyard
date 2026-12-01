# cmake-https-offline

State: planned; no executable enforcement is claimed.

Contract: The cmake product has no HTTPS downloader. Use shared pinned fetch/clone helpers and the offline FetchContent pattern rather than HTTPS file(DOWNLOAD) or FetchContent.

Intended home: `scripts/mavericks_fetch.sh`.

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
