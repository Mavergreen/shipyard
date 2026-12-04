# script-closure

State: implemented at the script-copy boundary. Run `script-closure.sh --verify-copy DIR NAME...` to check the copied files’ bytes, modes and paths against the shared closure. Pass computed or otherwise invisible dependencies under `scripts/` as additional names. Resources outside that directory have a separate scope.

Existing or intended home: `scripts/script-closure.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:19 (203–208)

Binding: Copy the transitive shared scripts/data closure via the closure tool; computed siblings and outside-scripts resources remain explicit limitations.

> - **A product that copies scripts out of shipyard copies their closure.** `sh "$SHIPYARD_SCRIPTS/script-closure.sh" NAME...`
>   prints, sorted, every path under `scripts/` the named scripts need at run time (themselves, what they source
>   or run beside them, and the pin or data files those read), transitively. Longboat and any other copier asks
>   it instead of keeping its own list, so a helper a script grows later (`fetch_stevedore.sh`, `stevedore.pin`,
>   `fetch-release-pkg.sh`, `source-date-epoch.sh`) arrives with it. It is a static scan of non-comment lines,
>   so a sibling named through a computed path is missed, and so is a file outside `scripts/` (`../components`, `../updater`).

### sdk-pinning-checked-on-what-ships:11 (2382–2397)

Binding: Finding: sdk-pin/script-closure/arm64-cxx-header-floor: set SDK/arch/floor before project via shared preset/toolchain or compiler isysroot; ship fetch dependencies, reject unpinned sysroot, clang22/ld64.lld on Linux, 10.9 never xcrun and same with/without CLT.

> **How a build complies:** configure through the shipyard presets (`mavericks-x86_64` / `macos-arm64`),
> or pass `-DCMAKE_TOOLCHAIN_FILE=<shipyard>/MavericksToolchain.cmake`. That sets the pinned SDK, the
> arch and the deployment target **before `project()`**, one arch per configure. A build that calls the
> compiler itself passes `-isysroot "$(sh "$SHIPYARD_SCRIPTS/fetch_sdk.sh" --arch <arch>)"`. A repo that
> ships `fetch_sdk.sh` (in a toolchain's `libexec/`, e.g.) ships `sdk-pins.sh` and `mavericks_fetch.sh`
> beside it; without `sdk-pins.sh` it exits 2 naming the missing file.
> `include(Mavericks)` fails a configure off 10.9 whose `CMAKE_OSX_SYSROOT` is not the pinned SDK.
> Linux builds both arches: the toolchain file selects Darwin and the configured arch, and the
> compiler is clang22's Linux archive with `ld64.lld` (`--target=arm64-apple-macos11.0 -fuse-ld=lld
> --ld-path=<clang22>/bin/ld64.lld` for arm64, with `--no-default-config`; arm64 C++ and Objective-C++ also
> `-nostdinc++ -isystem <SDK>/usr/include/c++/v1`, the 11.3 SDK's own libc++ headers; see "arm64 is built
> on Linux").
> A 10.9 host (x86_64 only) pins too, because Xcode 6.1+ defaults to the 10.10 SDK
> there: the toolchain file uses the same fetched pin and never asks xcrun, so a 10.9 build is the
> same with or without the Command Line Tools (vision area 18 A; swift-gg found the old xcrun probe
> running ten times in one ninja build, 2026-10-18).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
