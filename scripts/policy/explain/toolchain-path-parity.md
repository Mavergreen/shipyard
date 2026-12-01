# toolchain-path-parity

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

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
