# cmake-version-paired

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/shipyard-launcher.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `shipyard-consume-its-facilities-never-hand-roll-them:10` (lines 141–148): **Configure, test and package with `shipyard-cmake` / `shipyard-ctest` / `shipyard-cpack`** — in workflows and in `build/*.sh` alike. These POSIX sh launchers exec the sibling cmake product's tools. `shipyard-cmake` appends shipyard's prefi

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
