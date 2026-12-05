# export-exclusions

State: implemented in the installed helper. Link reads the rendered
`exports-exclude` array and omits every named product-relative path, and
everything under an entry ending in `/`. The
fixture verifies exclusions and ordinary exports from `bin`, `sbin` and
`share/man/man1` for both bare and line-suffixed links.

Implementation: `scripts/mavergreen.sh`. Tier: installed helper operation.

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

### install-layout-and-identity:5 (2861–2863)

Binding: Finding:  export-exclusions: product bin/sbin/man exported by default, repeatable tree-relative --exclude suppresses entries; shipyard excludes bare cmake tools.

> Everything in a product's `bin/`, `sbin/` and `share/man/man*/` is exported by default; `--exclude
> <path in the tree>` keeps one out (shipyard excludes `bin/cmake`, `bin/ctest` and `bin/cpack`, so
> only its `shipyard-*` launchers reach the farm; the cmake product excludes those bare names too).

### the-manifest-product-mavergreen-plist:12 (2927–2927)

Binding: Finding:  manifest-generated/export-exclusions: repeatable --exclude tree-relative paths omitted from farm.

> | `exports-exclude` | `--exclude`, repeatable | tree-relative paths kept out of the farm |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
