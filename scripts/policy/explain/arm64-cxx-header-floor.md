# arm64-cxx-header-floor

State: implemented in shared Linux arm64 toolchain configuration.

The default arm64 compiler selects the pinned SDK. C++ and Objective-C++ use
the SDK's libc++ headers through -nostdinc++ and the explicit SDK header path.
The native Linux fixture builds both languages, observes their header roots
and Mach-O floor, and rejects APIs outside the 11.0 deployment floor.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-toolchain-one-product-default-target-10-9-x86-64:3 (308–313)

Binding: Finding: explicit-target-complete: target sets floor/SDK without extra flags on every host after merge; arm64-cxx-header-floor for temporary flags, host arm64 11.0 with SDK 11.3; requires-on-host or NEW toolchain-sdk-both: sdk10-9 and sdk11-3 required on all hosts.

> **A merged toolchain's explicit target works with no extra flags on every host.**
> `clang --target=arm64-apple-macos11` (and each family's equivalent) takes its floor and SDK from the
> arch it names. Until clang-22 merges, shipyard still passes arm64 its own flags (`--no-default-config`,
> `ld64.lld` and the 11.3 SDK's libc++ headers; see "SDK pinning"). On Apple Silicon "the
> host" means arm64 at 11.0 with the 11.3 SDK, the family's arm64, never the running macOS with Xcode's
> SDK. So a toolchain requires `sdk10-9` and `sdk11-3` on every host.

### arm64-is-built-on-linux:3 (1276–1281)

Binding: Finding: arm64-cxx-header-floor: Linux C/ObjC no-default-config, C++/ObjC++ use SDK11.3 libc++12 headers via nostdinc++/isystem to match 11.0 library; availability annotations stop newer API.

> **arm64 must not link `/usr/lib/libc++.1.dylib` with mismatched headers.** Linux arm64 C and Objective-C
> compile with clang22 and `--no-default-config`; C++ and Objective-C++ also get `-nostdinc++ -isystem
> <SDK>/usr/include/c++/v1`, the 11.3 SDK's own libc++ 12 headers, which match the SDK's
> `/usr/lib/libc++.1.dylib` that 11.0 ships. An API beyond that floor then fails at compile time through
> the SDK's availability annotations (proven with `std::atomic::wait`) instead of at launch with a missing
> symbol. clang22's newer libc++ headers would compile and then break on 11.0.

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
