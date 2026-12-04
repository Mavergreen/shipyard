# dev-prefix-override

State: implemented by the launcher's search order and the shared consumer template.

The launcher appends the installed prefix after caller entries. A successful
probe selects the scripts beside the chosen modules. An explicit
SHIPYARD_SCRIPTS directory is honored without a probe. The installed fixture
covers the development override, explicit CI input, launcher fallback and a
failed configure that printed a plausible prefix.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:10 (146–153)

Binding: Use launchers everywhere; append installed prefix after developer entries, enforce paired/minimum cmake on macOS only, retain compatibility links and give a missing-product hint.

>   **Configure, test and package with `shipyard-cmake` / `shipyard-ctest` / `shipyard-cpack`** — in
>   workflows and in `build/*.sh` alike. These POSIX sh launchers exec the sibling cmake product's tools.
>   `shipyard-cmake` appends shipyard's prefix to `CMAKE_PREFIX_PATH`, after the developer's entries.
>   On macOS, `MavericksShipyardConfig.cmake` accepts only a cmake product paired with a shipyard
>   (`<prefix>/cmake/bin/cmake` beside `<prefix>/shipyard/bin/shipyard-cmake`) at or above the
>   pinned upstream version. Foreign and older cmakes are refused by name. Linux skips this refusal.
>   Compatibility links at `shipyard/bin/{cmake,ctest,cpack}` keep existing build directories
>   regenerating. A missing cmake product produces an installation hint, not a dangling farm link.

### shipyard-consume-its-facilities-never-hand-roll-them:15 (179–181)

Binding: Develop shipyard with an own-prefix install and CMAKE_PREFIX_PATH first; the dev copy needs no paired sibling cmake.

>   `--install` is for **developing shipyard itself**. Install into a prefix of your own and override
>   one configure with `CMAKE_PREFIX_PATH=<that prefix> shipyard-cmake …`; it is searched first, so the
>   launcher appends the installed prefix after yours. The dev copy needs no cmake beside it.

### shipyard-consume-its-facilities-never-hand-roll-them:17 (194–201)

Binding: Use exported SHIPYARD_SCRIPTS after install action; otherwise use byte-identical shared msc discovery with documented PATH/absolute fallback and coordinated dev-prefix behavior.

> - **After `install@v1`, use `$SHIPYARD_SCRIPTS`** — the action exports the installed scripts dir.
>   **Everywhere else, source `msc.sh`**: copy `$SHIPYARD_SCRIPTS/templates/msc.sh` to your repo's
>   `build/msc.sh` and `. build/msc.sh`. It honours `SHIPYARD_SCRIPTS` when CI has set it, and otherwise
>   asks `shipyard-cmake` (from `PATH`, else `/usr/local/mavergreen/bin/shipyard-cmake`, so a shell
>   that predates the install still works) where `find_package(MavericksShipyard)` lands — so a
>   `CMAKE_PREFIX_PATH` dev override moves the scripts together with the modules. The gate requires your copy to match the
>   template **byte for byte**: eleven hand-kept copies had already drifted into three variants. Change
>   it in shipyard, not in your repo.
