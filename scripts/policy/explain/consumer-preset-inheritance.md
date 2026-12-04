# consumer-preset-inheritance

State: implemented for current tracked consumer architecture presets.

Contract: Product x86_64/arm64 presets inherit shared target presets and do not supply binaryDir or a shared root; local overrides use ignored uniquely named presets.

Runner: `scripts/policy/rules/presets.sh`.

Each declared `x86_64` or `arm64` configure preset must inherit the matching
installed Shipyard preset. The checker traverses local parents in the same
file and refuses their competing directory and root values. A consumer
may declare only its supported architecture. Includes outside the installed
shared preset path require separate source ownership evidence.

Evidence: `tests/policy-consumer-presets-test.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### build-out-of-the-source-tree-onto-fast-local-storage:11 (420–422)

Binding: Finding:  target-default/preset-root-derived: shared preset target semantics; consumer x86_64/arm64 inherits shared names without binaryDir or root. NEW consumer-preset-inheritance if no exact contract.

>   `mavericks-x86_64` is 10.9 x86_64 on any host; `macos-arm64` is 11.0 arm64 on Linux or a modern
>   Mac. A consumer's presets are named `x86_64` and `arm64`, supply neither `MAVERICKS_BUILD_ROOT` nor
>   `binaryDir`, and just inherit:

Run `shipyard-check --root ROOT` for checkout results.
