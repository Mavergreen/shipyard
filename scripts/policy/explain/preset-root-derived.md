# preset-root-derived

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/assert-tree-clean.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### build-out-of-the-source-tree-onto-fast-local-storage:9 (409–411)

Binding: Finding:  preset-root-derived: shared hidden presets derive own binaryDir from caller MAVERICKS_BUILD_ROOT and sourceDirName, keyed per checkout.

> - **shipyard's shared hidden presets (`mavericks-x86_64` and `macos-arm64`) take the build root from
>   the caller's `MAVERICKS_BUILD_ROOT` and derive their OWN `binaryDir` from it, keyed by
>   `${sourceDirName}`:**

### build-out-of-the-source-tree-onto-fast-local-storage:11 (415–417)

Binding: Finding:  target-default/preset-root-derived: shared preset target semantics; consumer x86_64/arm64 inherits shared names without binaryDir or root. NEW consumer-preset-inheritance if no exact contract.

>   `mavericks-x86_64` is 10.9 x86_64 on any host; `macos-arm64` is 11.0 arm64 on Linux or a modern
>   Mac. A consumer's presets are named `x86_64` and `arm64`, supply neither `MAVERICKS_BUILD_ROOT` nor
>   `binaryDir`, and just inherit:

### build-out-of-the-source-tree-onto-fast-local-storage:13 (421–429)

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

### build-out-of-the-source-tree-onto-fast-local-storage:23 (455–456)

Binding: Finding:  user-presets-private and preset-root-derived: override root via env or ignored CMakeUserPresets.json.

> - **To move the build, export `MAVERICKS_BUILD_ROOT`, or repoint it in a gitignored
>   `CMakeUserPresets.json`** that inherits and sets the variable:

### build-out-of-the-source-tree-onto-fast-local-storage:24 (457–462)

Binding: Finding: EXAMPLE JSON local preset inherits x86_64 and overrides root; canonical :23 and :25; do not require this exact user path.

>   ```json
>   {"version": 6,
>    "configurePresets": [
>      {"name": "x86_64-local", "inherits": "x86_64",
>       "environment": {"MAVERICKS_BUILD_ROOT": "/private/tmp/build/$env{USER}"}}]}
>   ```

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
