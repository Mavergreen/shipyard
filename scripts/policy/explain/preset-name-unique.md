# preset-name-unique

State: implemented by an explicit local CMake preset read.

Runner: `scripts/policy/rules/local-preset-names.sh`. Tier: operation.

Use the reader when working with a private `CMakeUserPresets.json`. It asks
the selected native `shipyard-cmake` or `cmake` to list all presets without
configuring or executing the project. CMake checks duplicate names within
each category across the shared file, private file and their includes. A
different category can reuse the same name. [CMake preset documentation](https://cmake.org/cmake/help/latest/manual/cmake-presets.7.html).

```sh
sh scripts/policy/rules/local-preset-names.sh --root . --out /tmp/local-preset-names.tsv
```

`--cmake COMMAND` selects a particular CMake launcher. The result reports
the engine version and verdict without including private preset names or
values. The regular checkout audit omits private preset files.

Evidence: `tests/policy-local-preset-names-test.sh` exercises the native
reader, including the Shipyard launcher, with inherited and conflicting
presets.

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
