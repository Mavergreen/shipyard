# unset-root-refusal

State: implemented at the shared build entry.

The CMake toolchain rejects a preset with an empty build-root input before SDK
or compiler setup. A direct configure with its own build directory remains
supported. The fixture checks both cases.

## Source context

A bare preset can fail before the toolchain if CMake cannot create its binary directory. The verified diagnostic here comes from the toolchain once CMake reaches it with an empty preset build root.

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### build-out-of-the-source-tree-onto-fast-local-storage:14 (435–443)

Binding: Finding:  build-root-default: launchers/build_universal default empty or unset root to TMPDIR/mm-build, TMPDIR falls back /tmp; Linux install exports RUNNER_TEMP or /tmp; exported root wins, bare cmake needs exported root or launcher. NEW unset-root-refusal for toolchain failure rather than root-directory build.

> - **`shipyard-cmake`, `shipyard-ctest`, `shipyard-cpack` and `build_universal.sh` default an unset or
>   empty `MAVERICKS_BUILD_ROOT` to `$TMPDIR/mm-build`** (`/tmp` when `TMPDIR` is unset; GitHub's
>   Linux runners leave it unset, so `install@v1` exports `TMPDIR` as `$RUNNER_TEMP` or `/tmp` there). An exported
>   value wins. A bare `cmake --preset` with it unset puts `binaryDir` at `/<checkout>-x86_64`, and CMake
>   creates that directory before the toolchain file runs. As a non-root user, CMake fails first ("Unable
>   to (re)create the private pkgRedirects directory: /<checkout>-x86_64/..."). As root, the directory is
>   created at `/` and the toolchain then refuses: `MAVERICKS_BUILD_ROOT is unset: set it, or configure
>   through shipyard-cmake`. Either way, export `MAVERICKS_BUILD_ROOT` or use `shipyard-cmake`. Presets
>   cannot express a default, so the launchers are the entry point that works everywhere.
