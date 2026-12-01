# progress-observable

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/mavericks_fetch.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `shipyard-consume-its-facilities-never-hand-roll-them:23` (lines 221–222): **Use its facilities for 10.9-correctness — do NOT reinvent SDK fetching, floors, build-mode handling, updaters, signing, or compat checks:**
- `shipyard-consume-its-facilities-never-hand-roll-them:24` (lines 224–224): | Facility (CMake fn · script) | Does | Don't hand-roll |
- `shipyard-consume-its-facilities-never-hand-roll-them:25` (lines 225–225): |---|---|---|
- `shipyard-consume-its-facilities-never-hand-roll-them:26` (lines 226–226): | `mavericks_build_mode` · `MavericksMode` · `mavericks_mode.sh` | reports the build host: `mavericks` on a 10.9.x host, `modern` anywhere else | arch/host detection |
- `shipyard-consume-its-facilities-never-hand-roll-them:27` (lines 227–227): | `mavericks_fetch_sdk` · `fetch_sdk.sh` | the pinned, integrity-checked MacOSX10.9 SDK | fetching an SDK yourself |
- `shipyard-consume-its-facilities-never-hand-roll-them:28` (lines 228–228): | `RequireAppleClang` | enforces Apple `/usr/bin/clang` for a configure that still declares it; every caller is a leftover, not an exception (see "The compiler: clang22 on every host") | assuming the toolchain |
- `shipyard-consume-its-facilities-never-hand-roll-them:29` (lines 229–229): | `mavericks_assert_binary_compatible` · `MavericksCompatGuard` · `assert_binary_compatible.sh` | proves a built binary is 10.9-safe (floor + recorded SDK + symbol set; with `OBJC_STRICT`, every Objective-C send) | a bespoke compat check |
- `shipyard-consume-its-facilities-never-hand-roll-them:30` (lines 230–230): | `mavericks_add_updater_app` · `MavericksSparkle` · `stage_updater.sh` | builds/stages the Sparkle updater (self-fetches the framework) | wiring Sparkle by hand |
- `shipyard-consume-its-facilities-never-hand-roll-them:31` (lines 231–231): | `apply_patches.sh SRC PATCHDIR` | applies `PATCHDIR/*.patch` to an unpacked source once, in name order with no fuzz; records their SHA-256s in `SRC/.mavergreen-patches`, no-ops on the same set, refuses a tree patched with another | a hand
- `shipyard-consume-its-facilities-never-hand-roll-them:32` (lines 232–232): | `build_component_pkg.sh` · `set_install_floor.sh` | builds a component `.pkg`; stamps the 10.9.5 install floor on a product `.pkg` (see "Seam hosts", below) | `pkgbuild`, `productbuild`, editing the pkg Distribution |
- `shipyard-consume-its-facilities-never-hand-roll-them:33` (lines 233–233): | `sign_and_appcast.sh` · `gen_appcast.sh` | EdDSA-signs + renders the appcast (fetches `ed25519-sign` via `gh`) | rolling your own signing |
- `shipyard-consume-its-facilities-never-hand-roll-them:34` (lines 234–234): | `mavericks_fetch` · `MavericksFetch` · `mavericks_fetch.sh` (`shipyard_fetch_pinned`, `shipyard_fetch_verified`) | fetches a tarball against a pinned SHA-256 | ad-hoc `curl` |
- `shipyard-consume-its-facilities-never-hand-roll-them:35` (lines 235–235): | `shipyard_curl URL OUT\|-` · `mavericks_fetch.sh` | one download, retried from scratch on a reset, a stall, HTTP 429 or 5xx (up to `SHIPYARD_FETCH_TRIES`, default 5); a 404 fails at once; `OUT` appears only complete, and `-` prints the bo
- `shipyard-consume-its-facilities-never-hand-roll-them:36` (lines 236–236): | `fetch_pinned_source.sh` | a GitHub source at its pinned commit, as GitHub's tarball of it, verified by a pinned SHA-256 and extracted afresh: no git | `curl … \| tar` of an archive URL |
- `shipyard-consume-its-facilities-never-hand-roll-them:37` (lines 237–237): | `pkg_read.sh` | a family `.pkg` read the same way on every host: `expand`, one component's `payload`, its `list` (the format of `lsbom -p fmug`), the manifest's `plist` keys, and `facts` (identifiers, versions, install-location, `hostArch
- `shipyard-consume-its-facilities-never-hand-roll-them:38` (lines 238–238): | `build_updater.sh` | a product's Sparkle updater `.app` from its inputs, per arch with clang22 and merged, on Linux, a modern Mac or 10.9 | a per-repo copy of the per-arch configure and `lipo-merge-tree.sh` merge |
- `shipyard-consume-its-facilities-never-hand-roll-them:39` (lines 239–239): | `fetch_product_pkg.sh` | one component of a pinned Mavergreen release's `.pkg` (`librecaulk.a` out of Recaulk's, say), verified against that release's `SHA256SUMS`, picked by the identifier the registry gives its short name, extracted afr
- `shipyard-consume-its-facilities-never-hand-roll-them:40` (lines 241–254): **Seam hosts.** `build_component_pkg.sh`, `set_install_floor.sh`, `build-base-component.sh`, `package-system-replace.sh` and the pkg readers (`artifact-facts.sh`, `fetch_product_pkg.sh`) run on any host, through stevedore, the C packager th
- `shipyard-consume-its-facilities-never-hand-roll-them:41` (lines 256–259): **Shipyard's shell helpers are named `shipyard_*`** (`shipyard_curl`, `shipyard_fetch_verified`, `shipyard_sdk_pin`, `shipyard_stop_gui_instance`, ...). The old `mav_*` names are gone (2026-10-15). A release tagged before its repo moved to 
- `shipyard-consume-its-facilities-never-hand-roll-them:42` (lines 261–268): **`MAVERGREEN_PROGRESS=1` makes the fetch scripts report progress.** Set it and `mavericks_fetch.sh` (and so `fetch_sdk.sh`, `fetch_pinned_source.sh`, `fetch_sparkle_framework.sh`) say what they are doing on stderr: downloading, verifying a

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
