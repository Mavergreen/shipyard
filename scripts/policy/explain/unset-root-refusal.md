# unset-root-refusal

State: planned; no executable enforcement is claimed.

Contract: A bare-cmake configure without exported MAVERICKS_BUILD_ROOT fails instead of selecting a root-directory build. Shared launchers supply the normal local temporary default.

Intended home: `MavericksToolchain.cmake`.

## Source context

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
