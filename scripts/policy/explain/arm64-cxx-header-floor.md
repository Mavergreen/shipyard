# arm64-cxx-header-floor

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `MavericksToolchain.cmake`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `arm64-is-built-on-linux:1` (lines 1245–1245): ### arm64 is built on Linux
- `arm64-is-built-on-linux:2` (lines 1247–1259): **An arm64 slice is built on Linux, never on a macOS runner without a named blocker.** Three entries produce it; on Linux all use clang22 and `ld64.lld` against the pinned 11.3 SDK at deployment target 11.0 (on a modern Mac the `macos-arm64
- `arm64-is-built-on-linux:3` (lines 1261–1266): **arm64 must not link `/usr/lib/libc++.1.dylib` with mismatched headers.** Linux arm64 C and Objective-C compile with clang22 and `--no-default-config`; C++ and Objective-C++ also get `-nostdinc++ -isystem <SDK>/usr/include/c++/v1`, the 11.
- `arm64-is-built-on-linux:4` (lines 1268–1271): **Where it is smoked.** Pure-Go arm64 is proven statically, with no macOS ("Pure-Go arm64 slices are proven on Linux"). Every other arm64 slice keeps one late `modern-smoke` on a macOS arm64 runner, which check 39 gates to publishing runs o
- `arm64-is-built-on-linux:5` (lines 1273–1280): **Why:** the family's own toolchain targets arm64 from Linux, so the macOS runner bought only the launch, and that is the smoke's job. A scarce runner is spent once per release instead of once per build. **What it costs:** a Linux build is 

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
