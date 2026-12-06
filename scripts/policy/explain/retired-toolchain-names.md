# retired-toolchain-names

State: implemented by the shared family conventions gate on both hosts.

The gate inspects tracked shell, workflow, CMake and preset source outside
the test directories. It reports removed toolchain names and same-line
comparisons against old mode values, with the matching replacement. An
existing grandfathered path or a scoped toolchain-names declaration applies
only to that path. CMake independently rejects the retired variable during
configuration, including when a previously configured build caches it.

Installed CMake presets reject inheritance from `mavericks-native` and
`mavericks-cross`. Inherit `mavericks-x86_64` for the 10.9 x86_64 build.
A consumer that loads `MavericksMode.cmake` gets a configure error if
`MAVERICKS_EXPECTED_MODE` is defined. Remove the variable from the preset
or arguments. If an existing build directory caches it, reconfigure with
`--fresh`.

This source check observes same-line comparisons. It cannot follow a mode
copied into another variable or a case pattern on a later line. The shared
family conventions workflow runs the same script as the ordinary local
gate and reports scoped exceptions with the source path.

## Source context

CMake 3.28 and 4.5 use different messages for unresolved inheritance. Both refuse the removed presets. After the source presets are corrected, `--fresh` clears a stale cached CMake variable.

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### build-out-of-the-source-tree-onto-fast-local-storage:15 (444–447)

Binding: Finding:  retired-toolchain-names: removed presets have no aliases, migrate to mavericks-x86_64; reject MAVERICKS_EXPECTED_MODE and refresh old cache.

> - **The old preset names are gone, with no stand-ins.** A consumer still inheriting
>   a preset shipyard removed on 2026-11-25 (`mavericks-native`, `mavericks-cross`) gets CMake's own "Could not find inherited preset" error;
>   inherit `mavericks-x86_64`. `MAVERICKS_EXPECTED_MODE` is gone: defining it anywhere stops the
>   configure, and a build directory from an older shipyard that cached it reconfigures with `--fresh`.

### build-out-of-the-source-tree-onto-fast-local-storage:17 (449–449)

Binding: Finding:  retired-toolchain-names: remove mavericks_require_expected_mode call; no replacement shim.

>   - `mavericks_require_expected_mode()` is removed. CMake stops with "Unknown CMake command"; delete the call.

### build-out-of-the-source-tree-onto-fast-local-storage:18 (450–450)

Binding: Finding:  retired-toolchain-names: delete MAVERICKS_EXPECTED_MODE.

>   - `MAVERICKS_EXPECTED_MODE` is gone, as above; delete it.

### build-out-of-the-source-tree-onto-fast-local-storage:19 (451–453)

Binding: Finding:  retired-toolchain-names: use mavericks/modern mode values, not native/cross; avoid silent false comparisons.

>   - The build mode's values are renamed: `native` is now `mavericks`, and `cross` is now `modern`
>     (`mavericks_build_mode`, `MAVERICKS_MODE`, `mavericks_mode.sh`). A comparison against an old value
>     fails nothing by itself; it is simply false everywhere, so compare against the new values.

### build-out-of-the-source-tree-onto-fast-local-storage:20 (454–455)

Binding: Finding:  retired-toolchain-names: replace native/cross presets with mavericks-x86_64 and macos-arm64 for arm64.

>   - The presets `mavericks-native` and `mavericks-cross` are now `mavericks-x86_64` and, for an arm64
>     build, `macos-arm64`.

### build-out-of-the-source-tree-onto-fast-local-storage:21 (457–457)

Binding: Finding:  retired-toolchain-names: check 41 refuses removed names; canonical :17–:20.

>   Conventions check 41 refuses each of these by name.

### family-conventions-checked-not-just-written-down:46 (3431–3431)

Binding: Finding:  retired-toolchain-names: check41 rejects specified retired function/variable/presets and old mode comparisons in tracked nontest files, scoped path grandfather or reason+exit; names replacements and documents parser misses, retire after clean release cycle.

> | **41.** No tracked `*.sh`, `*.yml`, `*.yaml`, `*.cmake`, `CMakeLists.txt`, `*.bats` or `CMakePresets.json` outside `tests/` and `test/` names, outside a whole comment line or a trailing ` #…` remark, `mavericks_require_expected_mode`, `MAVERICKS_EXPECTED_MODE`, the preset `mavericks-native` or `mavericks-cross`, or compares `MAVERICKS_MODE` or `mavericks_mode` (the variable, the function or `mavericks_mode.sh`) with `native` or `cross` on the same line (`= cross`, `!= cross`, `STREQUAL "cross"`, a quoted `"native"`, a `native|cross` case list), unless the path is grandfathered or INGREDIENTS.md declares `- toolchain-names:<path>: <reason, exit>`. Each message names the replacement: delete the call or the variable; `mavericks-x86_64` or `macos-arm64`; the values `mavericks` and `modern`. **Known false negatives:** a mode copied into another variable first, and a `case` whose patterns sit on later lines. Revisit (and retire the check) when no family repo has needed it for one release cycle after the unified-toolchains wave | The unified toolchains (2026-11-25) removed these names, and `@v1` carries the removal to every consumer at once. A removed preset or function fails loudly, but a comparison against an old mode value is simply false everywhere, so a repo builds the wrong way and can ship it. This turns that silent break into a named one, with the fix. It refuses; it is not a shim |

See `tests/check-family-conventions-10-test.sh` for native gate fixtures.
