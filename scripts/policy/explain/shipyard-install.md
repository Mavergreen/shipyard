# shipyard-install

State: implemented for the shared install action. Tier: operation.

The action resolves the selected release from its own ref. On macOS it fetches
the pinned CMake package and installs it before Shipyard. On Linux it stages the
resolved version into the installation prefix. The same installed-prefix
validator is available locally and used by both action paths before exporting
the scripts and launchers. The fixture reads and exercises the actual platform
steps with offline package and Installer substitutes. Adoption by downstream
workflows is measured separately.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:2 (72–77)

Binding: Install via install@v1 with pinned cmake before package and exported PATH/scripts; use find_package, without ordinary consumer prefix overrides, vendoring or manual install.

> - Install via its **action**: `uses: Mavergreen/shipyard/.github/actions/install@v1`. On a macOS
>   runner it verifies and installs the pinned cmake product first, then shipyard's released `.pkg`.
>   It adds `/usr/local/mavergreen/bin` to `$GITHUB_PATH` (a
>   job's steps are not login shells, so `paths.d` never reaches them) and exports `SHIPYARD_SCRIPTS`
>   (`/usr/local/mavergreen/shipyard/share/cmake/MavericksShipyard/scripts`). Consume the CMake
>   side with `find_package` — **no `CMAKE_PREFIX_PATH`, no vendored copy, no hand-run `--install`.**

### shipyard-consume-its-facilities-never-hand-roll-them:4 (81–85)

Binding: Example independently prescribes install@v1 and the shared configure/build/test launchers on Linux; it is not a duplicate of secret configuration.

>   ```yaml
>   - uses: Mavergreen/shipyard/.github/actions/install@v1
>   - run: shipyard-cmake --preset x86_64 && shipyard-cmake --build --preset x86_64
>   - run: shipyard-ctest --preset x86_64
>   ```

### shipyard-consume-its-facilities-never-hand-roll-them:5 (87–100)

Binding: Prerequisites/failures belong to the shared action; package/tree parity excludes updater; PATH and environment point into that prefix; shared compiler defaults forbid bespoke flags or recursion; fallback and revisit triggers are scoped.

>   On Linux install@v1 first checks every tool shipyard and a build need
>   (`linux-prerequisites.sh`: cmake, make, curl, git, tar, gzip, cpio, xz, python3 with PyYAML, CA
>   certificates), installing the missing ones with apt as root or under `sudo -n`, else failing once
>   naming them all. So no product keeps an apt list for shipyard. It then lays down the pkg's own
>   `/usr/local/mavergreen/shipyard` from the ref you pinned, staged as the pkg is
>   (`stage-shipyard-prefix.sh`, `package-pkg.sh --tree-only`; a test holds the trees equal, less the
>   updater), links the launchers into `/usr/local/mavergreen/bin` on `PATH`, and points
>   `SHIPYARD_SCRIPTS` and `MavericksShipyard_DIR` into it. There the launchers run the host's
>   `cmake` (a consumer's stand-in `cmake` must not exec `shipyard-cmake`: the launcher refuses the
>   loop), and the toolchain file gives every compiler not named the pinned clang22 with its
>   `ld64.lld`. Never hand-roll `-DCMAKE_TOOLCHAIN_FILE`/`-DCMAKE_C_COMPILER` on Linux. Without root,
>   `sudo -n` or a writable `/usr/local/mavergreen`, the prefix is `~/.local/mavergreen/shipyard`, said
>   on stderr. Revisit when the cmake product ships a Linux build, or a family Linux build needs a
>   tool the list lacks (add it there, not to the product).

### shipyard-consume-its-facilities-never-hand-roll-them:7 (107–121)

Binding: Shared products input brings transitive requires; preserve Linux install paths and owned manifest; one version per prefix is replaced atomically, with existing clang pins/cache/fallback and revisit conditions preserved.

>   To install another family product, pass `with: { products: "SHORT@TAG ..." }`: its requires come
>   with it, so never hand-roll a `gh release download` plus `installer`. On Linux each product lands at
>   the same `/usr/local/mavergreen/SHORT` as its pkg, owned by the runner user and marked by the pkg's
>   own `mavergreen.plist`: its release's `SHORT-TAG-linux-x86_64.tar.gz` when it has one, else its pkg's
>   host-neutral payload, and `sdk10-9`/`sdk11-3` from `fetch_sdk.sh`; `fetch_clang22.sh` uses that same
>   clang22 prefix. Path parity is the point (Go build IDs hash absolute toolchain paths). A prefix holds
>   **one version**, and nothing swaps the version a caller already resolved: `install-products.sh`
>   stages a replacement beside the prefix and renames it in whole, and `fetch_clang22.sh` never
>   replaces a prefix that holds another release, putting its pin in the per-user cache beside it (one
>   job can need two: a product's own clang22 pin and shipyard's `objc-receipt-clang`), saying so on
>   stderr, without path parity for that one. Revisit when a Linux runner lacks sudo, or when a build
>   that needs path parity is handed the side-by-side copy. A Linux
>   host with no root, no working `sudo -n` and no writable `/usr/local/mavergreen` (a container run as
>   a bare uid) has `fetch_clang22.sh` fall back to its per-user cache, saying so on stderr: that trigger
>   firing in a container, not on a runner, so it is not yet the revisit.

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

### version-scaffolding-shared-wrapped:6 (1502–1502)

Binding: Finding: shipyard-install/version-wrapper: CI installs shipyard before wrapper computes version.

> - **Install shipyard before computing the version** in CI: the wrapper needs `$SHIPYARD_SCRIPTS`.

### common-mistakes:11 (3999–3999)

Binding: Use installed @v1 normally rather than vendoring shipyard or SHA-pinning the action.

> - Vendoring shipyard or pinning its action to a SHA → consume `@v1` via the install action.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
