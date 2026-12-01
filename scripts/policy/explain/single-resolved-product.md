# single-resolved-product

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/fetch_clang22.sh`. Tier: operation.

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

### one-copy-of-a-product-per-build:2 (2069–2077)

Binding: Finding: single-resolved-product/bundled-requires: only pin-selected copy visible; detect second and fail with fix; bundled copy leads, consumers add no second include/library path, update via bundler pin; revisit legitimate simultaneous copies.

> When two copies of one Mavergreen product are both visible to a build, the build uses only the copy its
> pins chose. A product never stacks with another copy of itself. A product that detects a second copy
> fails loudly and names the fix; it never picks one silently. A product that bundles another (clang22
> ships Recaulk) leads with its bundled copy: its consumers add no include or library path for the
> bundled product, and they get newer copies by bumping the bundling product's pin.
> Evidence: iterm built with clang22 plus `-isystem /usr/local/mavergreen/recaulk/include/recaulk` while
> clang.cfg already added the bundled overlay. The overlays' guarded `#include_next` made the second copy
> swallow the SDK's `sys/cdefs.h`, leaving `__BEGIN_DECLS` undefined (2026-11-28).
> Revisit trigger: a product legitimately needs two copies of itself visible at once.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
