# user-presets-private

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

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

### family-conventions-checked-not-just-written-down:88 (3643–3646)

Binding: Finding:  user-presets-private: committed CMakePresets requires ignored CMakeUserPresets; no committed presets no requirement.

> **20. A repo that commits `CMakePresets.json` must gitignore `CMakeUserPresets.json`.** That file
> is the per-developer build-location override, beside an exported `MAVERICKS_BUILD_ROOT`. Left unignored it sits in
> `git status` and gets committed by accident, pinning everyone to one person's paths. A repo with
> no committed presets file has no override channel and is not asked about one.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
