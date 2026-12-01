# build-outside-source

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/assert-tree-clean.sh`. Tier: checkout.

Source obligations (frozen skill at 49620af0):

- `build-out-of-the-source-tree-onto-fast-local-storage:1` (lines 389–389): ## Build OUT of the source tree, onto fast local storage
- `build-out-of-the-source-tree-onto-fast-local-storage:2` (lines 391–394): **A family checkout may live on NFS, so never put a build directory under `${sourceDir}`.** `~/Documents/code` is an NFS automount on the maintainer's 10.9 box; every `.o`, every link, and every test fixture written under the source tree go
- `build-out-of-the-source-tree-onto-fast-local-storage:3` (lines 396–396): Measured on macho-tools, same commit, same compiler, full configure + build:
- `build-out-of-the-source-tree-onto-fast-local-storage:4` (lines 398–398): | build directory | wall | CPU |
- `build-out-of-the-source-tree-onto-fast-local-storage:5` (lines 399–399): |---|---|---|
- `build-out-of-the-source-tree-onto-fast-local-storage:6` (lines 400–400): | local disk | **2.96s** | 88% |
- `build-out-of-the-source-tree-onto-fast-local-storage:7` (lines 401–401): | in-tree on NFS | **11.16s** | 25% |
- `build-out-of-the-source-tree-onto-fast-local-storage:8` (lines 403–407): User time was identical (1.78s vs 1.81s) — the entire 3.8x is I/O wait, which is why the CPU figure collapses. It compounds: an agent-driven session runs dozens of builds per task (one per commit, one per mutation test, one per verification
- `build-out-of-the-source-tree-onto-fast-local-storage:9` (lines 409–411): - **shipyard's shared hidden presets (`mavericks-x86_64` and `macos-arm64`) take the build root from the caller's `MAVERICKS_BUILD_ROOT` and derive their OWN `binaryDir` from it, keyed by `${sourceDirName}`:**
- `build-out-of-the-source-tree-onto-fast-local-storage:10` (lines 412–414): ```json "binaryDir": "$env{MAVERICKS_BUILD_ROOT}/${sourceDirName}-x86_64" ```
- `build-out-of-the-source-tree-onto-fast-local-storage:11` (lines 415–417): `mavericks-x86_64` is 10.9 x86_64 on any host; `macos-arm64` is 11.0 arm64 on Linux or a modern Mac. A consumer's presets are named `x86_64` and `arm64`, supply neither `MAVERICKS_BUILD_ROOT` nor `binaryDir`, and just inherit:
- `build-out-of-the-source-tree-onto-fast-local-storage:12` (lines 418–420): ```json {"name": "x86_64", "inherits": "mavericks-x86_64"} ```
- `build-out-of-the-source-tree-onto-fast-local-storage:13` (lines 421–429): `${sourceDirName}` is the name of the checkout directory, so it differs per checkout — this matters because shipyard itself has three checkouts in this tree at once, and a repo can be checked out under more than one path spelling. A `binary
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

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
