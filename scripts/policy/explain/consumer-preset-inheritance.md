# consumer-preset-inheritance

State: planned; no executable enforcement is claimed.

Contract: Product x86_64/arm64 presets inherit shared target presets and do not supply binaryDir or a shared root; local overrides use ignored uniquely named presets.

Intended home: `scripts/check-family-conventions.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### build-out-of-the-source-tree-onto-fast-local-storage:11 (420–422)

Binding: Finding:  target-default/preset-root-derived: shared preset target semantics; consumer x86_64/arm64 inherits shared names without binaryDir or root. NEW consumer-preset-inheritance if no exact contract.

>   `mavericks-x86_64` is 10.9 x86_64 on any host; `macos-arm64` is 11.0 arm64 on Linux or a modern
>   Mac. A consumer's presets are named `x86_64` and `arm64`, supply neither `MAVERICKS_BUILD_ROOT` nor
>   `binaryDir`, and just inherit:

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
