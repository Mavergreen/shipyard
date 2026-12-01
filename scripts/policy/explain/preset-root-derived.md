# preset-root-derived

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

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
