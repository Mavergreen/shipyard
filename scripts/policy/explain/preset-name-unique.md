# preset-name-unique

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/assert-tree-clean.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### build-out-of-the-source-tree-onto-fast-local-storage:24 (462–467)

Binding: Finding: EXAMPLE JSON local preset inherits x86_64 and overrides root; canonical :23 and :25; do not require this exact user path.

>   ```json
>   {"version": 6,
>    "configurePresets": [
>      {"name": "x86_64-local", "inherits": "x86_64",
>       "environment": {"MAVERICKS_BUILD_ROOT": "/private/tmp/build/$env{USER}"}}]}
>   ```

### build-out-of-the-source-tree-onto-fast-local-storage:25 (468–469)

Binding: Finding:  preset-name-unique: local preset name must not shadow shared preset.

>   Preset names must be unique across both files, so a local preset takes a new
>   name rather than shadowing the shared one.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
