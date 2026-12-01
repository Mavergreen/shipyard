# cmake-version-paired

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/shipyard-launcher.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:9 (129–139)

Binding: Interactive installation puts pinned-minimum cmake before shipyard; reject missing/older cmake. Whole prefixes, launcher-only farm, login PATH and independent updaters retain the stated layout.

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

### shipyard-consume-its-facilities-never-hand-roll-them:10 (141–148)

Binding: Use launchers everywhere; append installed prefix after developer entries, enforce paired/minimum cmake on macOS only, retain compatibility links and give a missing-product hint.

>   **Configure, test and package with `shipyard-cmake` / `shipyard-ctest` / `shipyard-cpack`** — in
>   workflows and in `build/*.sh` alike. These POSIX sh launchers exec the sibling cmake product's tools.
>   `shipyard-cmake` appends shipyard's prefix to `CMAKE_PREFIX_PATH`, after the developer's entries.
>   On macOS, `MavericksShipyardConfig.cmake` accepts only a cmake product paired with a shipyard
>   (`<prefix>/cmake/bin/cmake` beside `<prefix>/shipyard/bin/shipyard-cmake`) at or above the
>   pinned upstream version. Foreign and older cmakes are refused by name. Linux skips this refusal.
>   Compatibility links at `shipyard/bin/{cmake,ctest,cpack}` keep existing build directories
>   regenerating. A missing cmake product produces an installation hint, not a dangling farm link.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
