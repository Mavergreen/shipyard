# consumer-no-prefix-override

State: planned; no executable enforcement is claimed.

Contract: Ordinary consumers use find_package with the installed shipyard action and do not supply CMAKE_PREFIX_PATH, vendor shipyard or hand-run install. A deliberate shipyard development prefix override remains allowed.

Intended home: `scripts/policy/workflow/model.sh`.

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
