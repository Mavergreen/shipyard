# portable-readers

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/install-products.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `shipyard-consume-its-facilities-never-hand-roll-them:1` (lines 70–70): ## shipyard: consume its facilities, never hand-roll them
- `shipyard-consume-its-facilities-never-hand-roll-them:2` (lines 72–77): - Install via its **action**: `uses: Mavergreen/shipyard/.github/actions/install@v1`. On a macOS runner it verifies and installs the pinned cmake product first, then shipyard's released `.pkg`. It adds `/usr/local/mavergreen/bin` to `$GITHU
- `shipyard-consume-its-facilities-never-hand-roll-them:3` (lines 79–79): **Linux build: the same steps as on macOS, nothing product-specific.**
- `shipyard-consume-its-facilities-never-hand-roll-them:4` (lines 81–85): ```yaml - uses: Mavergreen/shipyard/.github/actions/install@v1 - run: shipyard-cmake --preset x86_64 && shipyard-cmake --build --preset x86_64 - run: shipyard-ctest --preset x86_64 ```
- `shipyard-consume-its-facilities-never-hand-roll-them:5` (lines 87–100): On Linux install@v1 first checks every tool shipyard and a build need (`linux-prerequisites.sh`: cmake, make, curl, git, tar, gzip, cpio, xz, python3 with PyYAML, CA certificates), installing the missing ones with apt as root or under `sudo
- `shipyard-consume-its-facilities-never-hand-roll-them:6` (lines 102–105): The updater is no exception: `build_updater.sh` builds it on Linux, a modern Mac and 10.9 alike ("The updater builds with clang22"). Package tests read the pkg with `pkg_read.sh` (`list`, `facts`, `plist`, `payload`), never `pkgutil`, `lsbo
- `shipyard-consume-its-facilities-never-hand-roll-them:7` (lines 107–121): To install another family product, pass `with: { products: "SHORT@TAG ..." }`: its requires come with it, so never hand-roll a `gh release download` plus `installer`. On Linux each product lands at the same `/usr/local/mavergreen/SHORT` as 
- `shipyard-consume-its-facilities-never-hand-roll-them:8` (lines 123–127): On every runner it also makes **PyYAML** importable for the job's own `python3` (`pip --user`, only when missing; it never swaps in another interpreter). The conventions gate needs it to parse workflows, and a product repo's suite runs that
- `shipyard-consume-its-facilities-never-hand-roll-them:9` (lines 129–139): **Installing shipyard: cmake first, then the pkg.** Install the [cmake product](https://github.com/Mavergreen/cmake/releases) at or above `components/cmake/version`; shipyard's preinstall refuses an absent or older product. Download shipyar
- `a-rust-product-builds-on-linux:1` (lines 1169–1169): ### A Rust product builds on Linux
- `a-rust-product-builds-on-linux:2` (lines 1171–1177): **A Rust product's 10.9 binary is built by cargo on `ubuntu-latest`, with the environment `cargo-env.sh` prints.** It names the pinned Mavergreen/rust (`fetch_rust.sh components/rust`: an installed `/usr/local/mavergreen/rust` at the pin, e
- `a-rust-product-builds-on-linux:3` (lines 1179–1196): ```yaml build: runs-on: ubuntu-latest timeout-minutes: 60 steps: - uses: actions/checkout@v7 with: { fetch-depth: 0, persist-credentials: false } - uses: Mavergreen/shipyard/.github/actions/install@v1 - name: Build out of tree run: echo "MA
- `a-rust-product-builds-on-linux:4` (lines 1198–1204): `build.sh` runs `"$CARGO" build --release --locked`: `CARGO_BUILD_TARGET` is `x86_64-apple-darwin`, so the binary lands in `$CARGO_TARGET_DIR/x86_64-apple-darwin/release/`. Anything that must **run** at build time (man pages, completions) c
- `a-rust-product-builds-on-linux:5` (lines 1206–1206): | On a Mac | On Linux |
- `a-rust-product-builds-on-linux:6` (lines 1207–1207): |---|---|
- `a-rust-product-builds-on-linux:7` (lines 1208–1208): | `pkgutil --expand` + `tar` of a toolchain pkg (`build/fetch-rust.sh`) | `fetch_rust.sh`, `fetch_product_pkg.sh`, `pkg_read.sh` |
- `a-rust-product-builds-on-linux:8` (lines 1209–1209): | `plutil`, `PlistBuddy` | `stevedore plist get`, `pkg_read.sh plist` |
- `a-rust-product-builds-on-linux:9` (lines 1210–1210): | `otool`, `lipo`, `nm`, `ar`, `strip`, `install_name_tool` | `$OTOOL`, `$LIPO`, `$NM`, `$AR`, `$STRIP`, `$INSTALL_NAME_TOOL` (clang22's `llvm-*`, which `cargo-env.sh` sets) |
- `a-rust-product-builds-on-linux:10` (lines 1211–1211): | `ditto`, `pkgbuild`, `productbuild` | `stage_product.sh`, `build_component_pkg.sh`, `set_install_floor.sh` |
- `a-rust-product-builds-on-linux:11` (lines 1212–1212): | the updater from `/usr/bin/clang` and RequireAppleClang | `build_updater.sh ... --clang22-pin "$SHIPYARD_SCRIPTS/../components/clang22" --arch x86_64` |
- `a-rust-product-builds-on-linux:12` (lines 1213–1213): | `codesign` | nothing: a 10.9 x86_64 binary needs no signature |
- `a-rust-product-builds-on-linux:13` (lines 1215–1218): **A Linux job that runs out of memory adds swap and builds on `/mnt`** (recommended, for a big Rust build on `ubuntu-latest` especially). After a step that removes what the runner preinstalls and the build does not use, it adds 8 GB of swap
- `a-rust-product-builds-on-linux:14` (lines 1220–1227): ```yaml - name: Swap and build root on /mnt run: | sudo fallocate -l 8G /mnt/mavergreen-swap && sudo chmod 600 /mnt/mavergreen-swap sudo mkswap /mnt/mavergreen-swap && sudo swapon /mnt/mavergreen-swap sudo mkdir -p /mnt/mm-build && sudo cho
- `a-rust-product-builds-on-linux:15` (lines 1229–1230): **Revisit when** GitHub's Linux runners have enough memory for the family's largest Rust build, a shared shipyard action replaces this recipe, or a family workflow proves a different recipe.
- `a-rust-product-builds-on-linux:16` (lines 1232–1235): Off macOS, shipyard's own Mach-O readers default to clang22's `llvm-*` even with none of those variables set, and never to the host's GNU `ar` or `nm`, which cannot read Mach-O and mangle Darwin archives whose members share a name. `cargo-e
- `a-rust-product-builds-on-linux:17` (lines 1237–1243): **Why:** the rust release ships a Linux-hosted toolchain that targets 10.9, so a Rust product's macOS runner bought nothing a Linux one cannot do. ripgrep 16.0.0 built this way passes the compat guard and artifact conformance and runs on 10

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
