# clang-cache-fallback

State: planned; no executable enforcement is claimed.

Contract: Preserve an existing different clang22 prefix and use a side-by-side per-user pinned cache with a stderr diagnostic. Without root, sudo or a writable shared prefix use that cache too. Revisit when a Linux runner lacks sudo or a parity-dependent build receives the cache; a bare-uid container alone does not trigger that revisit.

Intended home: `scripts/fetch_clang22.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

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
