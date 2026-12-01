# standalone-relocatable

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/stage_pkg_from_archive.sh`. Tier: artifact.

Source obligations (frozen skill at 49620af0):

- `standalone-archive:1` (lines 2693–2693): ## Standalone archive
- `standalone-archive:2` (lines 2695–2700): **A release that publishes a product `.pkg` also publishes `<short>-<version>-macos-<arch>.tar.gz`** (`<arch>` is `universal`, `x86_64` or `arm64`, as the product ships): one top directory `<short>-<version>/` holding the product's tree, be
- `standalone-archive:3` (lines 2702–2704): **The archive is the primary artifact, and the pkg is derived from it** (ruling 2026-11-23). The derivation is three declared steps and nothing else, so what separates the two forms can be read without building either:
- `standalone-archive:4` (lines 2706–2708): 1. **Drop the bundled requirements.** `packaging/<short>.standalone-bundled` has one `SHORT PATH` line per requirement the archive carries in its tree (PATH relative to `<short>-<version>/`); the pkg leaves each out, with any directory that
- `standalone-archive:5` (lines 2709–2711): 2. **Keep `requires`.** Every bundled SHORT must be one of the product's `requires`, since the pkg installs that product instead of carrying it; the same `--requires` go to the derivation and to `stage_product.sh`.
- `standalone-archive:6` (lines 2712–2713): 3. **Add the pkg-only paths**, `--pkg-only SRC=DEST`, where the archive has nothing: an uninstall hook that names the install location, say.
- `standalone-archive:7` (lines 2715–2725): - **Archive first, then the pkg.** Stage the tree and its apps in a root holding nothing else and archive it with `sh "$SHIPYARD_SCRIPTS/stage_standalone.sh" ROOT SHORT VERSION ARCH dist/<archive>`. Then `sh "$SHIPYARD_SCRIPTS/stage_pkg_fro
- `standalone-archive:8` (lines 2726–2734): - **New adopters go archive-first; a product already shipping pkg-first converts at its next release.** Until then pkg-first keeps working: `stage_standalone.sh STAGED_PKG_ROOT ...` reads the root `stage_product.sh` filled for the pkg, leav
- `standalone-archive:9` (lines 2735–2739): - **A script in the archive never names `/usr/local/mavergreen`**, not in a comment, not in a fallback. It finds its own files from its own location, and a bundled sibling product relative to the tree, so the one script runs from wherever t
- `standalone-archive:10` (lines 2740–2745): - **The bytes repeat.** `stage_standalone.sh` runs on Linux, 10.9 or modern macOS. Entries are sorted, stamped at `source-date-epoch.sh`'s time, root:wheel where the tar can say so (10.9's bsdtar 2.8 cannot, and it says so), and gzipped wit

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
