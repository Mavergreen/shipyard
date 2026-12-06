# user-presets-private

State: implemented by the default family conventions gate and the strict checkout rule.

Check 20 protects the local override whenever the repository tracks root shared
presets, including checkouts without a release workflow.

Runner: `scripts/policy/rules/checkout.sh`. Tier: checkout.

Tracked root shared presets require an effective tracked root ignore declaration for the local override. Native Git evaluates frozen declarations without ambient configuration or excludes; general patterns are accepted and negations remain effective. A tracked local override fails. Missing shared presets are not applicable; untracked candidates do not create the obligation. Changed or linked declarations/shared presets block. This contract checks privacy, not preset JSON content or inheritance.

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
