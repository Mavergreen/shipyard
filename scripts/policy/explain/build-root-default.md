# build-root-default

State: implemented at the shared build entry.

The installed launchers and universal build operation source one defaulting rule.
An exported root wins. Otherwise the host temporary directory, or /tmp, supplies
mm-build. The Linux install action prepares TMPDIR from RUNNER_TEMP when needed.

## Source context

The historical quotation below includes a runner environment observation and one CMake diagnostic. The current contract follows the action's conditional TMPDIR assignment and the shared toolchain's refusal.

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

### build-out-of-the-source-tree-onto-fast-local-storage:22 (458–459)

Binding: Finding:  build-root-default: non-CMake scripts read exported root, same TMPDIR/mm-build fallback.

> - **A script-driven repo (no CMake presets) reads `$MAVERICKS_BUILD_ROOT` from the
>   environment directly**, with the same `${TMPDIR}/mm-build` fallback if it is unset.

### arm64-is-built-on-linux:2 (1262–1274)

Binding: Finding: arm64-linux: Linux clang22/ld64.lld SDK11.3 floor11.0, named blocker for Mac runner; preset/build_universal/cargo entries; merge requires both arch, equal non-Mach-O and new out; Rust target-scoped variables no global SDKROOT, fail missing aarch64 stdlib (currently unproven); build-root-default for unset root and launcher.

> **An arm64 slice is built on Linux, never on a macOS runner without a named blocker.** Three entries
> produce it; on Linux all use clang22 and `ld64.lld` against the pinned 11.3 SDK at deployment target 11.0 (on a modern Mac the `macos-arm64` preset uses Apple clang):
> the hidden `macos-arm64` preset (a product's preset inherits it as `arm64`, binary directory
> `$env{MAVERICKS_BUILD_ROOT}/${sourceDirName}-arm64`), `scripts/build_universal.sh --source DIR --out DIR
> [--x86_64-preset NAME] [--arm64-preset NAME]` (each arch built with its preset, merged by
> `lipo-merge-tree.sh --require-archs "x86_64 arm64"`; it refuses a non-Mach-O file that differs between
> the arches and an existing `--out`), and `cargo-env.sh --arch arm64` (target-scoped `aarch64_apple_darwin`
> variables, the 11.3 SDK, `MACOSX_DEPLOYMENT_TARGET=11.0`, `CARGO_BUILD_TARGET`, never a global
> `SDKROOT`; it refuses a rust with no `lib/rustlib/aarch64-apple-darwin`). Rust arm64 waits on rust
> shipping the aarch64 standard library: the released pin has none, so that path is unproven end to end.
> A bare `cmake --preset` with `MAVERICKS_BUILD_ROOT` unset fails: as non-root, CMake cannot create
> `/<checkout>-<arch>`; as root, the toolchain refuses after CMake creates it. `shipyard-cmake` is the entry
> point that works everywhere (see "Build OUT of the source tree").
