# updater-deadlock-observable

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/build_updater.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `sparkle-updater:1` (lines 2133–2133): ## Sparkle updater
- `sparkle-updater:2` (lines 2135–2142): - **An update of a large pkg can sit forever after it has installed** (Sparkle 1.27.3, measured 2026-10-18 updating clang22-cross on Golden Gate). The privileged helper runs `installer -verboseR`, whose output goes to an 8 KB socket nothing
- `sparkle-updater:3` (lines 2143–2144): - Every product ships a Sparkle updater `.app` that **must not link the product it updates** (self-update circularity — assert with `otool -L`). EdDSA-signed; private key is the `SPARKLE_PRIVATE_KEY` secret.
- `sparkle-updater:4` (lines 2145–2150): - **`SPARKLE_PRIVATE_KEY` is an ORGANIZATION secret, visible to every public Mavergreen repo: a new repo sets nothing.** It keeps being listed as a per-repo setup step; it is not one. A private repo gets it empty, on the org's free plan, th
- `sparkle-updater:5` (lines 2151–2168): - **An updater's identity is derived, never chosen.** From the product's registry line (`<short> <pkg identifier> <repo>`), `product-name.sh` derives the bundle id `<pkg identifier>.updater`, the app `Library/Application Support/Mavergreen/
- `sparkle-updater:6` (lines 2169–2173): - **The updater builds with clang22 on every host, Linux and Mac alike, through the same function.** Pin clang22 in `components/clang22/version` (a Renovate `github-releases` manager on `Mavergreen/clang-22`); its Linux archive is verified 
- `sparkle-updater:7` (lines 2174–2174): - Linux: the pinned `linux-x86_64` archive, verified against the release's `SHA256SUMS`.
- `sparkle-updater:8` (lines 2175–2175): - A Mac: the `clang22-cross` pkg, through stevedore, until clang-22 merges.
- `sparkle-updater:9` (lines 2176–2177): - Mac OS X 10.9: the `clang22` pkg, since `clang22-cross` does not run there and 10.9 has no AArch64 backend, so x86_64 only.
- `sparkle-updater:10` (lines 2178–2181): - Either Mac: an installed `clang22-cross` (`clang22` on 10.9) at the pinned release. An updater-only configure sets `MAVERICKS_REQUIRE_APPLECLANG OFF` before `include(Mavericks)`. The AppleClang gate is per configure, not per target, and i
- `sparkle-updater:11` (lines 2182–2185): ```sh -DCMAKE_OBJC_COMPILER="$CL/bin/clang" -DCMAKE_OBJC_COMPILER_TARGET=<arch>-apple-macos<floor> -DCMAKE_OBJC_FLAGS=--no-default-config -DCMAKE_EXE_LINKER_FLAGS=-fuse-ld=lld ```
- `sparkle-updater:12` (lines 2186–2190): x86_64 is at 10.9 and arm64 at 11.0. CMake's own compiler checks need these flags on Linux. Merge the two apps with `lipo-merge-tree.sh` under `LIPO="$CL/bin/llvm-lipo"`, and give the compat guard clang22's `OTOOL`, `LIPO`, `NM` and `STRING
- `sparkle-updater:13` (lines 2191–2196): ```sh app="$(sh "$SHIPYARD_SCRIPTS/build_updater.sh" --product <short> --display-name "<name>" \ --confirm-title "<title>" --confirm-body "<body>" --pubkey updater/ed25519_key.pub \ --version "$VERSION" --clang22-pin components/clang22 --ar
- `sparkle-updater:14` (lines 2197–2198): which configures shipyard's `updater/product` project per arch, merges, and prints the `.app`. The arches are the product's decision; arm64 is built on Linux or a modern Mac, not 10.9.

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
