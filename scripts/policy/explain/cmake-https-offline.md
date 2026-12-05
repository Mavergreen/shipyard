# cmake-https-offline

State: implemented by the checkout policy.

The native reader checks tracked authored CMake files for HTTPS operands in
`file(DOWNLOAD)`, `FetchContent_Declare` and `FetchContent_Populate`. It
recognizes multiline invocations and bracket arguments. Comments, quoted
examples and local sources can pass. When a download operand starts with
an unresolved expansion, the check requires explicit source evidence.

Fetch dependencies through a shared pinned fetch helper and give CMake the
local source directory or archive.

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

See `tests/policy-cmake-https-offline-test.sh` for the public gate fixture.
