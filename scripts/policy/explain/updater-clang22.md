# updater-clang22

State: implemented. The shared updater build selects the pinned host compiler, checks that the requested architecture is available, and applies the target floor before merging the measured output slices.

Existing or intended home: `scripts/build_updater.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:6 (102–105)

Binding: Updater builds with clang22 on all three hosts; package tests use the portable reader and include Linux postinstall/uninstall with STEVEDORE.

>   The updater is no exception: `build_updater.sh` builds it on Linux, a modern Mac and 10.9 alike
>   ("The updater builds with clang22"). Package tests read the pkg with `pkg_read.sh` (`list`, `facts`,
>   `plist`, `payload`), never `pkgutil`, `lsbom` or PlistBuddy, so they run on Linux too.
>   The package test runs in full on Linux, uninstall included: export `STEVEDORE` (from `fetch_stevedore.sh`) and the pkg's postinstall and `$ROOT/usr/local/bin/mavergreen --root "$ROOT" uninstall SHORT` read the manifest with it.

### shipyard-consume-its-facilities-never-hand-roll-them:38 (243–243)

Binding: Shared updater builder configures each arch with clang22 and merges on all three hosts; no per-repo duplicate.

> | `build_updater.sh` | a product's Sparkle updater `.app` from its inputs, per arch with clang22 and merged, on Linux, a modern Mac or 10.9 | a per-repo copy of the per-arch configure and `lipo-merge-tree.sh` merge |

### a-rust-product-builds-on-linux:11 (1227–1227)

Binding: Finding: updater-clang22: build_updater with pinned clang22 and arch, no Apple clang/RequireAppleClang as default.

> | the updater from `/usr/bin/clang` and RequireAppleClang | `build_updater.sh ... --clang22-pin "$SHIPYARD_SCRIPTS/../components/clang22" --arch x86_64` |

### sparkle-updater:6 (2184–2188)

Binding: Finding: updater-clang22/toolchain-pinned: same updater function across Linux/Mac, pin clang22 Renovate and verify release SHA256SUMS, fetch host toolchain root.

> - **The updater builds with clang22 on every host, Linux and Mac alike, through the same function.**
>   Pin clang22 in `components/clang22/version` (a Renovate `github-releases` manager on
>   `Mavergreen/clang-22`); its Linux archive is verified against that release's own `SHA256SUMS`, so
>   the version is the only pin. `CL="$(sh "$SHIPYARD_SCRIPTS/fetch_clang22.sh" components/clang22)"`
>   prints the toolchain root for this host, fetched, verified and cached:

### sparkle-updater:7 (2189–2189)

Binding: Finding: updater-clang22/fetch-verified: Linux uses pinned verified linux-x86_64 archive.

>   - Linux: the pinned `linux-x86_64` archive, verified against the release's `SHA256SUMS`.

### sparkle-updater:8 (2190–2190)

Binding: Finding: updater-clang22: modern Mac uses clang22-cross pkg via stevedore until merge.

>   - A Mac: the `clang22-cross` pkg, through stevedore, until clang-22 merges.

### sparkle-updater:9 (2191–2192)

Binding: Finding: updater-clang22: 10.9 uses clang22 pkg, x86_64 only until AArch64 backend exists.

>   - Mac OS X 10.9: the `clang22` pkg, since `clang22-cross` does not run there and 10.9 has no
>     AArch64 backend, so x86_64 only.

### sparkle-updater:10 (2193–2196)

Binding: Finding: updater-clang22/compiler-deviation: use matching installed Mac toolchain; updater-only configure disables RequireAppleClang before include while other callers retain gate, one configure per arch.

>   - Either Mac: an installed `clang22-cross` (`clang22` on 10.9) at the pinned release.
>   An updater-only configure sets `MAVERICKS_REQUIRE_APPLECLANG OFF` before `include(Mavericks)`. The
>   AppleClang gate is per configure, not per target, and it stays for every other caller. Configure once
>   per arch through `MavericksToolchain.cmake` with:

### sparkle-updater:11 (2197–2200)

Binding: Finding: EXAMPLE compiler flags canonical sparkle-updater:10/:12: pinned clang target, no-default-config and lld, not a shell command to execute literally.

>   ```sh
>   -DCMAKE_OBJC_COMPILER="$CL/bin/clang" -DCMAKE_OBJC_COMPILER_TARGET=<arch>-apple-macos<floor>
>   -DCMAKE_OBJC_FLAGS=--no-default-config -DCMAKE_EXE_LINKER_FLAGS=-fuse-ld=lld
>   ```

### sparkle-updater:12 (2201–2205)

Binding: Finding: updater-clang22: x86_64 floor10.9, arm64 floor11.0, merge via pinned llvm-lipo, off-Mac compat tools overrides; products call shared updater builder.

>   x86_64 is at 10.9 and arm64 at 11.0. CMake's own compiler checks need these flags on Linux. Merge the
>   two apps with `lipo-merge-tree.sh` under `LIPO="$CL/bin/llvm-lipo"`, and give the compat guard
>   clang22's `OTOOL`, `LIPO`, `NM` and `STRINGS` off macOS. shipyard's own updater is built this way by
>   `tests/lib/build-updater.sh`, in `release.yml`, in `ci.yml` and on Linux.
>   A product does none of this itself: it calls

### sparkle-updater:13 (2206–2211)

Binding: Finding: EXAMPLE builder invocation canonical sparkle-updater:12/:14: product/display/confirmation/key/version/pin/arch/icon/out options, one or both archs as decided.

>   ```sh
>   app="$(sh "$SHIPYARD_SCRIPTS/build_updater.sh" --product <short> --display-name "<name>" \
>     --confirm-title "<title>" --confirm-body "<body>" --pubkey updater/ed25519_key.pub \
>     --version "$VERSION" --clang22-pin components/clang22 --arch x86_64 [--arch arm64] \
>     --generic-icon --out-dir "$OUT")"
>   ```

### sparkle-updater:14 (2212–2213)

Binding: Finding: updater-clang22: shared builder configures per arch, merges and prints app; arm64 Linux or modern Mac, never 10.9.

>   which configures shipyard's `updater/product` project per arch, merges, and prints the `.app`. The
>   arches are the product's decision; arm64 is built on Linux or a modern Mac, not 10.9.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
