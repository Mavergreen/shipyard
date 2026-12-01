# build-step-parity

State: planned; no executable enforcement is claimed.

Contract: Linux and macOS use the same shared install, configure, build and test sequence; product-specific Linux wiring is refused.

Intended home: `scripts/policy/workflow/model.sh`.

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
