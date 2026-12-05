# script-location

State: implemented as a workflow check in `scripts/policy/workflow/script-location.sh`.

Run `sh scripts/policy/workflow/script-location.sh --root PRODUCT --out REPORT`
to inspect authored workflow and literal wrapper calls. A helper call uses
the same job's required install action export or a tracked, byte-identical
`msc.sh` sourced before it runs. The checker follows the actual checkout
path for literal wrappers and accepts the matched Shipyard source action in
its own checkout. Hardcoded installed paths and authored export overrides
fail. A tracked wrapper whose helper reachability or location cannot be
resolved reports blocked.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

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

### version-scaffolding-shared-wrapped:2 (1490–1493)

Binding: Finding: version-wrapper/msc-template: shared implementations, thin repo wrappers and product noun only local; RULING current byte-identical msc template and launcher discovery supersede stale CMake user registry discovery; current direct generator replaces old notes wrapper for new workflow callers only, wrapper retained for compatibility/tests. Adjudication: Use the current byte-identical msc launcher discovery, not the retired CMake user registry. Keep version wrappers; new workflow notes callers invoke the generator directly, retaining the old notes wrapper for compatibility only.

> - **`version.sh`, `lib.sh`, and `release-notes-file.sh` live in shipyard.** A repo carries only
>   thin wrappers: `build/msc.sh` locates the installed scripts (`$SHIPYARD_SCRIPTS` → CMake user package
>   registry → sibling checkout), and `build/version.sh` / `build/release-notes-file.sh` exec the shared
>   implementation. Only the product name passed to the notes builder is genuinely per-repo.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
