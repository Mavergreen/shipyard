# build-step-parity

State: implemented for shared CMake matrices and a selected build role's
original macOS-to-Ubuntu transition.

Contract: Linux and macOS use the same shared install, configure, build and test sequence; product-specific Linux wiring is refused.

`sh scripts/policy/workflow/model.sh build-step-parity --root . --entry
.github/workflows/ci.yml --out REPORT` checks a shared CMake job that declares
both Linux and macOS on its runner matrix. The source report binds the exact
checkout, expands the matrix, and checks the shared install, configure, build,
and test sequence for each matching configuration. The report distinguishes
separate late smoke jobs from a shared dual-host build role.

For a migrated build, supply `--macos-baseline COMMIT --job JOB --artifact
NAME` to compare one role against its full immutable first-parent baseline.
The check compares the shared installer, configure/build/test commands and
operative steps, and verifies the same required consumer of the named artifact.
The gh transition from `21766a5` to `f15fe7e9` exercises this path. Artifact
byte equivalence and runtime test results have separate evidence contracts.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:3 (79–79)

Binding: Linux uses the same build steps as macOS; no product-specific Linux variant.

>   **Linux build: the same steps as on macOS, nothing product-specific.**

### shipyard-consume-its-facilities-never-hand-roll-them:4 (81–85)

Binding: Example independently prescribes install@v1 and the shared configure/build/test launchers on Linux; it is not a duplicate of secret configuration.

>   ```yaml
>   - uses: Mavergreen/shipyard/.github/actions/install@v1
>   - run: shipyard-cmake --preset x86_64 && shipyard-cmake --build --preset x86_64
>   - run: shipyard-ctest --preset x86_64
>   ```

See `tests/policy-build-step-parity-test.sh` for paired matrices and
`tests/policy-build-transition-test.sh` for the original-history comparison.
