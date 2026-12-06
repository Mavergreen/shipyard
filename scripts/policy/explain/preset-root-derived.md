# preset-root-derived

State: implemented for the tracked shared CMake preset collection.

Runner: `scripts/policy/rules/presets.sh`. Tier: checkout.

Both shipped hidden target presets must derive their build directory
from the caller's `MAVERICKS_BUILD_ROOT`, the checkout's `sourceDirName`
and the target architecture. They pass the same caller root to the
toolchain guard. The native checker verifies the complete tracked JSON.

Evidence: `tests/policy-preset-roots-test.sh`.

The shared presets derive their path from the exported build root and the final
component of the source path. Two checkouts with the same directory name and
shared root select the same cache. Use a separate exported root for the second
checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### build-out-of-the-source-tree-onto-fast-local-storage:9 (414–416)

Binding: Finding:  preset-root-derived: shared hidden presets derive own binaryDir from caller MAVERICKS_BUILD_ROOT and sourceDirName, keyed per checkout.

> - **shipyard's shared hidden presets (`mavericks-x86_64` and `macos-arm64`) take the build root from
>   the caller's `MAVERICKS_BUILD_ROOT` and derive their OWN `binaryDir` from it, keyed by
>   `${sourceDirName}`:**

### build-out-of-the-source-tree-onto-fast-local-storage:10

The x86_64 preset uses this exact build directory declaration.

```json
"binaryDir": "$env{MAVERICKS_BUILD_ROOT}/${sourceDirName}-x86_64"
```

### build-out-of-the-source-tree-onto-fast-local-storage:11 (420–422)

Binding: Finding:  target-default/preset-root-derived: shared preset target semantics; consumer x86_64/arm64 inherits shared names without binaryDir or root. NEW consumer-preset-inheritance if no exact contract.

>   `mavericks-x86_64` is 10.9 x86_64 on any host; `macos-arm64` is 11.0 arm64 on Linux or a modern
>   Mac. A consumer's presets are named `x86_64` and `arm64`, supply neither `MAVERICKS_BUILD_ROOT` nor
>   `binaryDir`, and just inherit:

### build-out-of-the-source-tree-onto-fast-local-storage:13 (426–434)

Binding: Finding:  preset-root-derived and build-outside-source: checkout-specific binary dirs; no hardcoded developer paths or sourceDir/build-*; protect distinct checkout caches.

>   `${sourceDirName}` is the name of the checkout directory, so it differs per
>   checkout — this matters because shipyard itself has three checkouts in this tree
>   at once, and a repo can be checked out under more than one path spelling. A
>   `binaryDir` that did not vary by checkout would make two checkouts of the same
>   repo share one `CMakeCache.txt`, and CMake would refuse to reconfigure either one
>   ("does not match the source ... used to generate cache"). Leaving `binaryDir` out
>   of the consumer's own preset also removes a per-repo chance to typo the path. Do
>   NOT hardcode a developer's local path here, and do NOT use `${sourceDir}/build-*`
>   — both put the build back inside the (possibly NFS) source tree.

### build-out-of-the-source-tree-onto-fast-local-storage:23 (460–461)

Binding: Finding:  user-presets-private and preset-root-derived: override root via env or ignored CMakeUserPresets.json.

> - **To move the build, export `MAVERICKS_BUILD_ROOT`, or repoint it in a gitignored
>   `CMakeUserPresets.json`** that inherits and sets the variable:

### build-out-of-the-source-tree-onto-fast-local-storage:24 (462–467)

Binding: Finding: EXAMPLE JSON local preset inherits x86_64 and overrides root; canonical :23 and :25; do not require this exact user path.

>   ```json
>   {"version": 6,
>    "configurePresets": [
>      {"name": "x86_64-local", "inherits": "x86_64",
>       "environment": {"MAVERICKS_BUILD_ROOT": "/private/tmp/build/$env{USER}"}}]}
>   ```

Run `shipyard-check --root ROOT` for checkout results.
