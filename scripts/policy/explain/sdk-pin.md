# sdk-pin

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `MavericksToolchain.cmake`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `arm64-is-built-on-linux:1` (lines 1245–1245): ### arm64 is built on Linux
- `arm64-is-built-on-linux:2` (lines 1247–1259): **An arm64 slice is built on Linux, never on a macOS runner without a named blocker.** Three entries produce it; on Linux all use clang22 and `ld64.lld` against the pinned 11.3 SDK at deployment target 11.0 (on a modern Mac the `macos-arm64
- `arm64-is-built-on-linux:3` (lines 1261–1266): **arm64 must not link `/usr/lib/libc++.1.dylib` with mismatched headers.** Linux arm64 C and Objective-C compile with clang22 and `--no-default-config`; C++ and Objective-C++ also get `-nostdinc++ -isystem <SDK>/usr/include/c++/v1`, the 11.
- `arm64-is-built-on-linux:4` (lines 1268–1271): **Where it is smoked.** Pure-Go arm64 is proven statically, with no macOS ("Pure-Go arm64 slices are proven on Linux"). Every other arm64 slice keeps one late `modern-smoke` on a macOS arm64 runner, which check 39 gates to publishing runs o
- `arm64-is-built-on-linux:5` (lines 1273–1280): **Why:** the family's own toolchain targets arm64 from Linux, so the macOS runner bought only the launch, and that is the smoke's job. A scarce runner is spent once per release instead of once per build. **What it costs:** a Linux build is 
- `sdk-pinning-checked-on-what-ships:1` (lines 2337–2337): ## SDK pinning (checked on what ships)
- `sdk-pinning-checked-on-what-ships:2` (lines 2339–2339): **Every Mach-O we compile that is installed on anyone's Mac records a PINNED SDK, never the runner's:**
- `sdk-pinning-checked-on-what-ships:3` (lines 2341–2341): | Slice | Records | SDK comes from |
- `sdk-pinning-checked-on-what-ships:4` (lines 2342–2342): |---|---|---|
- `sdk-pinning-checked-on-what-ships:5` (lines 2343–2343): | x86_64 | minos 10.9, sdk 10.9 | `fetch_sdk.sh` (MacOSX10.9.sdk) |
- `sdk-pinning-checked-on-what-ships:6` (lines 2344–2344): | arm64 | minos 11.0, sdk 11.3 | `fetch_sdk.sh --arch arm64` (MacOSX11.3.sdk) |
- `sdk-pinning-checked-on-what-ships:7` (lines 2346–2346): This covers every toolchain's host slices too (clang22's and the cmake product's arm64 slices). The pins and the rule live in exactly one place, `scripts/sdk-pins.sh`.
- `sdk-pinning-checked-on-what-ships:8` (lines 2348–2353): **Fetch-only SDKs** are pinned by version beside the build targets: `shipyard_sdk_versions` lists every fetchable SDK, `shipyard_sdk_pin_version <ver>` gives its pin, and `fetch_sdk.sh --version <ver>` fetches it with the same cache and che
- `sdk-pinning-checked-on-what-ships:9` (lines 2355–2358): **An SDK product's short name** is `sdk` and its version with dots as hyphens, lowercased: 10.9 is `sdk10-9`, 11.3 `sdk11-3`, 26.1 `sdk26-1`, 10.4u `sdk10-4u`, and its pkg identifier is `dev.mavergreen.longboat.<short name>`. `shipyard_sdk_
- `sdk-pinning-checked-on-what-ships:10` (lines 2360–2365): **Why:** a 2026-09-24 audit of every family release found builds that go through `mavericks-clang`, the Go wrapper or an explicit sysroot recorded 10.9, while plain CMake builds with AppleClang silently linked the runner's SDK (26.5). That 
- `sdk-pinning-checked-on-what-ships:11` (lines 2367–2382): **How a build complies:** configure through the shipyard presets (`mavericks-x86_64` / `macos-arm64`), or pass `-DCMAKE_TOOLCHAIN_FILE=<shipyard>/MavericksToolchain.cmake`. That sets the pinned SDK, the arch and the deployment target **befo
- `sdk-pinning-checked-on-what-ships:12` (lines 2384–2398): **The SDK stays as Apple shipped it, on every host.** `fetch_sdk.sh` never converts the 10.9 SDK's `MH_DYLIB_STUB` libraries to `.tbd`. Stubs are the one form every family linker reads: lld reads both forms, but CLT 6.2's ld64-241.9 can't r
- `sdk-pinning-checked-on-what-ships:13` (lines 2400–2400): **Where it is enforced:**
- `sdk-pinning-checked-on-what-ships:14` (lines 2401–2403): - **At package time, on everything the release contains (the gate).** `artifact-facts.sh` emits a `macho` fact for every Mach-O slice in every pkg payload and shipped tarball, and conformance's `sdk-pin` rule checks each one. Check 21 alrea
- `sdk-pinning-checked-on-what-ships:15` (lines 2404–2406): - **Right after each build (early feedback).** The compat guard checks each slice against its arch's rule. `MAVERICKS_ALLOW_ARCHS` gives the exact arch set (`mavericks_assert_binary_compatible` passes `CMAKE_OSX_ARCHITECTURES`).
- `sdk-pinning-checked-on-what-ships:16` (lines 2408–2408): **Exemptions are declared, never implicit:**
- `sdk-pinning-checked-on-what-ships:17` (lines 2409–2413): - Prebuilt third-party files and build-only files that are never installed go under INGREDIENTS.md `## Conformance deviations` as `- sdk-pin:<glob>: <reason>`. The glob matches the path in the pkg payload, or the path inside the archive for
- `sdk-pinning-checked-on-what-ships:18` (lines 2414–2418): - The compat guard honours the same globs at build time. It matches each glob against the path exactly as its command line gives it, and reads INGREDIENTS.md from `MAVERICKS_DEVIATIONS_ROOT` (default: the current directory; `mavericks_asser
- `sdk-pinning-checked-on-what-ships:19` (lines 2419–2420): - An excuse covers the minos/SDK rule only. The guard still checks the file's arches and its post-10.9 imports and its Objective-C sends (by list, or measured when opted in). A malformed entry fails the guard, as it fails packaging.
- `sdk-pinning-checked-on-what-ships:20` (lines 2422–2431): **A vendor's prebuilt C++ archive may carry its own C++ runtime.** The family allows one libc++abi per process, the system's. Before linking a prebuilt `.a` that holds C++ (rusty_v8's V8, say), check it with `llvm-nm` for `___cxa_throw` or 
- `sdk-pinning-checked-on-what-ships:21` (lines 2432–2433): - Sparkle 1.27.3 is exempt **by content**: `sdk-pins.sh` lists the sha256 of its three Mach-O files, so only the exact pinned bytes pass.
- `sdk-pinning-checked-on-what-ships:22` (lines 2435–2435): **Known limits, stated rather than hidden:**
- `sdk-pinning-checked-on-what-ships:23` (lines 2436–2437): - **A kext records no version load command.** It is checked for arch only (x86_64), and its build must pass the 10.9 SDK.
- `sdk-pinning-checked-on-what-ships:24` (lines 2438–2440): - **A static archive's members compiled against the 10.9 SDK may record sdk `n/a`,** because the pinned SDK has no SDKSettings.json (only the opt-in sibling does). They must match minos, and `n/a` is accepted for x86_64 `OBJECT` files only 
- `sdk-pinning-checked-on-what-ships:25` (lines 2441–2444): - **A static archive built natively on 10.9 records no version at all.** 10.9's own clang (pre-Xcode 7) writes no version-min load command into a `.o`, only into what it links. So an x86_64 `OBJECT` that records neither minos nor SDK is acc

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
