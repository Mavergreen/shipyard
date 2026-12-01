# retired-toolchain-names

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/shipyard-launcher.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `build-out-of-the-source-tree-onto-fast-local-storage:14` (lines 430–438): - **`shipyard-cmake`, `shipyard-ctest`, `shipyard-cpack` and `build_universal.sh` default an unset or empty `MAVERICKS_BUILD_ROOT` to `$TMPDIR/mm-build`** (`/tmp` when `TMPDIR` is unset; GitHub's Linux runners leave it unset, so `install@v1
- `build-out-of-the-source-tree-onto-fast-local-storage:15` (lines 439–442): - **The old preset names are gone, with no stand-ins.** A consumer still inheriting a preset shipyard removed on 2026-11-25 (`mavericks-native`, `mavericks-cross`) gets CMake's own "Could not find inherited preset" error; inherit `mavericks
- `build-out-of-the-source-tree-onto-fast-local-storage:16` (lines 443–443): - **What else the unified toolchains removed or renamed (2026-11-25):**
- `build-out-of-the-source-tree-onto-fast-local-storage:17` (lines 444–444): - `mavericks_require_expected_mode()` is removed. CMake stops with "Unknown CMake command"; delete the call.
- `build-out-of-the-source-tree-onto-fast-local-storage:18` (lines 445–445): - `MAVERICKS_EXPECTED_MODE` is gone, as above; delete it.
- `build-out-of-the-source-tree-onto-fast-local-storage:19` (lines 446–448): - The build mode's values are renamed: `native` is now `mavericks`, and `cross` is now `modern` (`mavericks_build_mode`, `MAVERICKS_MODE`, `mavericks_mode.sh`). A comparison against an old value fails nothing by itself; it is simply false e
- `build-out-of-the-source-tree-onto-fast-local-storage:20` (lines 449–450): - The presets `mavericks-native` and `mavericks-cross` are now `mavericks-x86_64` and, for an arm64 build, `macos-arm64`.
- `build-out-of-the-source-tree-onto-fast-local-storage:21` (lines 452–452): Conventions check 41 refuses each of these by name.
- `build-out-of-the-source-tree-onto-fast-local-storage:22` (lines 453–454): - **A script-driven repo (no CMake presets) reads `$MAVERICKS_BUILD_ROOT` from the environment directly**, with the same `${TMPDIR}/mm-build` fallback if it is unset.
- `build-out-of-the-source-tree-onto-fast-local-storage:23` (lines 455–456): - **To move the build, export `MAVERICKS_BUILD_ROOT`, or repoint it in a gitignored `CMakeUserPresets.json`** that inherits and sets the variable:
- `build-out-of-the-source-tree-onto-fast-local-storage:24` (lines 457–462): ```json {"version": 6, "configurePresets": [ {"name": "x86_64-local", "inherits": "x86_64", "environment": {"MAVERICKS_BUILD_ROOT": "/private/tmp/build/$env{USER}"}}]} ```
- `build-out-of-the-source-tree-onto-fast-local-storage:25` (lines 463–464): Preset names must be unique across both files, so a local preset takes a new name rather than shadowing the shared one.
- `build-out-of-the-source-tree-onto-fast-local-storage:26` (lines 465–469): - **Do not "fix" this with a symlink** at `${sourceDir}/build-x86_64`. It works — CMake writes through it and the objects land locally — but a `.gitignore` entry written as `build-x86_64/` (with the trailing slash) matches a DIRECTORY and N
- `build-out-of-the-source-tree-onto-fast-local-storage:27` (lines 470–474): - **`scripts/assert-tree-clean.sh` is what actually enforces this**, not the presets themselves. It asks only what the source tree looks like before and after a build — never how the build was run — so it holds for CMake, make, a shell scri
- `family-conventions-checked-not-just-written-down:46` (lines 3399–3399): | **41.** No tracked `*.sh`, `*.yml`, `*.yaml`, `*.cmake`, `CMakeLists.txt`, `*.bats` or `CMakePresets.json` outside `tests/` and `test/` names, outside a whole comment line or a trailing ` #…` remark, `mavericks_require_expected_mode`, `MA

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
