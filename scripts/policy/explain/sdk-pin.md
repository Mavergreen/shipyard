# sdk-pin

State: implemented for shipped Mach-O SDK metadata. Tier: artifact.

The same artifact conformance reader is used for local distribution checks
and package CI. Every observed eligible x86_64 or arm64 slice is checked
against the architecture's shared SDK pin. A mismatch requires a scoped
declaration or an exact registered third-party content hash. Known 10.9
objects and x86_64 kexts can lack SDK metadata. The artifact result reports
those slices separately from the measured ones. Their configure and build
inputs need their own evidence.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:27 (232–232)

Binding: Fetch the integrity-checked pinned 10.9 SDK via the shared SDK facility.

> | `mavericks_fetch_sdk` · `fetch_sdk.sh` | the pinned, integrity-checked MacOSX10.9 SDK | fetching an SDK yourself |

### sdk-pinning-checked-on-what-ships:2 (2354–2354)

Binding: Finding: sdk-pin: every installed compiled Mach-O records pinned SDK, never runner SDK, including all host slices.

> **Every Mach-O we compile that is installed on anyone's Mac records a PINNED SDK, never the runner's:**

### sdk-pinning-checked-on-what-ships:5 (2358–2358)

Binding: Finding: sdk-pin: x86_64 records minos10.9/sdk10.9 from shared fetch.

> | x86_64 | minos 10.9, sdk 10.9 | `fetch_sdk.sh` (MacOSX10.9.sdk) |

### sdk-pinning-checked-on-what-ships:6 (2359–2359)

Binding: Finding: sdk-pin: arm64 records minos11.0/sdk11.3 from shared fetch.

> | arm64 | minos 11.0, sdk 11.3 | `fetch_sdk.sh --arch arm64` (MacOSX11.3.sdk) |

### sdk-pinning-checked-on-what-ships:7 (2361–2361)

Binding: Finding: sdk-pin: rule covers toolchain host slices and centralized sdk-pins.sh.

> This covers every toolchain's host slices too (clang22's and the cmake product's arm64 slices). The pins and the rule live in exactly one place, `scripts/sdk-pins.sh`.

### sdk-pinning-checked-on-what-ships:8 (2363–2368)

Binding: Every enumerated SDK except10.9/11.3 is fetch-only, never a build target. Preserve common verified cache/pin enumeration and checksum-source evidence; revisit need for another build target.

> **Fetch-only SDKs** are pinned by version beside the build targets: `shipyard_sdk_versions` lists every
> fetchable SDK, `shipyard_sdk_pin_version <ver>` gives its pin, and `fetch_sdk.sh --version <ver>` fetches it with
> the same cache and checksum check. A fetch-only SDK (every listed version but 10.9 and 11.3, for Longboat
> to offer) is no arch's build target, so `shipyard_sdk_rule` never accepts it. Each pin records where its sha256 came from: the mirror's published
> digest, or a cross-check against a second mirror when the first publishes none.
> Revisit trigger: a family product needs a fetch-only SDK as a build target.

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

### sdk-pinning-checked-on-what-ships:14 (2417–2419)

Binding: Finding: sdk-pin/artifact-gate-wired: package facts enumerate each slice in pkg and shipped archive, conformance checks every one.

> - **At package time, on everything the release contains (the gate).** `artifact-facts.sh` emits a
>   `macho` fact for every Mach-O slice in every pkg payload and shipped tarball, and conformance's
>   `sdk-pin` rule checks each one. Check 21 already makes every pkg-building repo run conformance.

### sdk-pinning-checked-on-what-ships:15 (2420–2422)

The post-build guard is the ordinary `scripts/assert_binary_compatible.sh`
check. The shared CMake helper forwards the configured architecture set from
`CMAKE_OSX_ARCHITECTURES` to `MAVERICKS_ALLOW_ARCHS` in the target's
`POST_BUILD` command. The guard defaults to x86_64 where no set is supplied.
The compatibility tests exercise both a valid universal image and an image
with one mismatched SDK under the same exact allowed architecture set.

Binding: Finding: sdk-pin/compat-floor: post-build guard checks each arch against sdk rule and exact MAVERICKS_ALLOW_ARCHS.

> - **Right after each build (early feedback).** The compat guard checks each slice against its arch's
>   rule. `MAVERICKS_ALLOW_ARCHS` gives the exact arch set (`mavericks_assert_binary_compatible` passes
>   `CMAKE_OSX_ARCHITECTURES`).

### sdk-pinning-checked-on-what-ships:21 (2448–2449)

Binding: Finding: sdk-pin: Sparkle exemption content-bound to exact hashes of three pinned Mach-O files, never blanket path.

> - Sparkle 1.27.3 is exempt **by content**: `sdk-pins.sh` lists the sha256 of its three Mach-O files, so
>   only the exact pinned bytes pass.

### sdk-pinning-checked-on-what-ships:23 (2452–2453)

Binding: Finding: sdk-pin: kext has no version command, check arch x86_64 and require 10.9 SDK build.

> - **A kext records no version load command.** It is checked for arch only (x86_64), and its build must
>   pass the 10.9 SDK.

### sdk-pinning-checked-on-what-ships:24 (2454–2456)

Binding: Finding: sdk-pin: x86_64 archive OBJECT may have SDK n/a with matching minos; arm64 must record SDK11.3.

> - **A static archive's members compiled against the 10.9 SDK may record sdk `n/a`,** because the pinned
>   SDK has no SDKSettings.json (only the opt-in sibling does). They must match minos, and `n/a` is accepted for x86_64
>   `OBJECT` files only (the 11.3 SDK ships SDKSettings.json, so arm64 members must record 11.3).

### sdk-pinning-checked-on-what-ships:25 (2457–2460)

Binding: Finding: sdk-pin: x86_64 OBJECT may lack both minos and SDK as produced by native 10.9 toolchain; not blanket exception for other slices.

> - **A static archive built natively on 10.9 records no version at all.** 10.9's own clang (pre-Xcode 7)
>   writes no version-min load command into a `.o`, only into what it links. So an x86_64 `OBJECT` that
>   records neither minos nor SDK is accepted. Every modern toolchain writes one, so only a 10.9-era build
>   produces that absence.

### artifact-conformance-checked-at-package-time:10 (2595–2595)

Binding: Finding:  version-scheme/identifier/bundle-id/launchd-label/install-path/manifest/base/sdk-pin/cxxabi-single: enforce declared version shape, family identifiers/layout/base order, archive floor10.9.5, pinned per-slice SDK and single C++ runtime; split into atomic contracts.

> | Siblings | the version has the shape of the scheme `## Versioning` declares (`<upstream>-mavericks.N` with none; see "Versioning"); pkg identifier, top-level bundle identifiers and launchd Labels under `dev.mavergreen.*`; installed files only where the family installs, with a manifest and the base component first (see "Install layout and identity", below); a product archive declares the 10.9.5 floor; every shipped Mach-O slice records its arch's pinned SDK (see "SDK pinning"); no shipped Mach-O carries or loads a second C++ runtime (below) |

### new-project-checklist:25 (3919–3921)

Binding: Finding:  sdk-pin: configure shared presets/toolchain or direct compiler isysroot shared fetched SDK, never hand-selected SDK.

> 15. Configure through the shipyard presets or `-DCMAKE_TOOLCHAIN_FILE=<shipyard>/MavericksToolchain.cmake`,
>     never an SDK by hand; a build that calls the compiler itself passes
>     `-isysroot "$(sh "$SHIPYARD_SCRIPTS/fetch_sdk.sh" --arch <arch>)"`. See "SDK pinning".

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
