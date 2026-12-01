# dev-prefix-override

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/shipyard-launcher.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `shipyard-consume-its-facilities-never-hand-roll-them:12` (lines 159–163): Point **GUI/IDE tooling** (CLion, VS Code's CMake Tools, an Xcode wrapper) and launchd jobs at `/usr/local/mavergreen/bin/shipyard-cmake`, by absolute path, as their CMake executable. They never run a login shell, so `paths.d` does not reac
- `shipyard-consume-its-facilities-never-hand-roll-them:13` (lines 165–166): CMake.app (`cmake-gui`) uses its own bundled CMake and cannot be pointed at the launcher. It can open a build directory first configured with `shipyard-cmake`.
- `shipyard-consume-its-facilities-never-hand-roll-them:14` (lines 168–172): **The cmake product has no HTTPS downloader.** `file(DOWNLOAD https://…)` and HTTPS `FetchContent` fail with "Unsupported protocol". Its [README](https://github.com/Mavergreen/cmake#readme) documents the limit and offline FetchContent patte
- `shipyard-consume-its-facilities-never-hand-roll-them:15` (lines 174–176): `--install` is for **developing shipyard itself**. Install into a prefix of your own and override one configure with `CMAKE_PREFIX_PATH=<that prefix> shipyard-cmake …`; it is searched first, so the launcher appends the installed prefix afte

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
