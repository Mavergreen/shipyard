# product-disclaimer

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/render-manifest.sh`. Tier: decision.

Source obligations (frozen skill at 49620af0):

- `product-naming:1` (lines 749–749): ## Product naming
- `product-naming:2` (lines 751–752): Two registers, so the app reads as a recognizable "Mavericks ___" product while longer strings stay natural (and, for a repackaged third-party product, nominative rather than co-branded):
- `product-naming:3` (lines 754–756): - **App identity — "Mavericks Foo"** (brand-forward, discoverable, matches the `mavericks-foo` repo name). Use for: the `.app` bundle filename, `CFBundleName`/`CFBundleDisplayName`, the Sparkle updater `PRODUCT_NAME` (drives "A new version 
- `product-naming:4` (lines 757–759): - **Prose / longer strings — "Foo for Mavericks"** (descriptive; reads as "the real Foo, for the Mavericks OS"). Use for: the `.pkg` installer `--title`, the appcast `--channel-title`, README prose, and release notes.
- `product-naming:5` (lines 761–762): **A line's display names carry its line version.** Prose: "Go 1.27 for Mavericks". The updater's `CFBundleName` (`PRODUCT_NAME`): "Mavericks Go 1.27". Not gated.
- `product-naming:6` (lines 764–768): "Mavericks" here is the **OS** (10.9), so "Mavericks Tailscale" = "the Mavericks build of Tailscale" — which helps rather than hurts on the trademark front; keep the "unofficial community build, not affiliated with <upstream>" disclaimer re
- `product-naming:7` (lines 770–778): Never rename **functional identifiers** to match the display name: bundle IDs, executable names, `launchd` labels, `hostinfo.SetPackage`/equivalent, internal helper bundles, and asset filenames stay as they are. A Sparkle updater's function

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
