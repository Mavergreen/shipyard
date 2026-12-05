# toolchain-path-parity

State: implemented in the shared action environment writer. It checks the
three launchers, scripts directory and CMake config under the selected prefix
before publishing build paths. The portable fixtures exercise both publishing
modes, reject an incomplete installation and compare the real Linux-staged
prefix with the product package.

Existing or intended home: `scripts/install-products.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
