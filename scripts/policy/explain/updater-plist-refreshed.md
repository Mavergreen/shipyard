# updater-plist-refreshed

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `MavericksSparkle.cmake`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `sparkle-updater:15` (lines 2200–2205): `mavericks_add_updater_app` gives the updater `--no-default-config` (clang22's `clang.cfg` would add Recaulk and libc++ to it) and `-fuse-ld=lld`. Given one arch and a deployment target, it also gives it `--target=<arch>-apple-macos<floor>`
- `sparkle-updater:16` (lines 2206–2209): - **The updater is `LSUIElement`, so the silent probe is invisible from launch: no Dock icon and no focus change;** only `--user` and the post-install alerts become a normal app (`mav_foreground()`) and come forward, before they show any UI
- `sparkle-updater:17` (lines 2210–2216): - **Pane-hint mode tells a pane "no update" from "couldn't check".** With `PANE_HINT_KEY <key>`, a found update writes the version to `<key>` and no update removes it; either also writes `<key>CheckedAt`, an `NSDate`, in the same defaults d
- `sparkle-updater:18` (lines 2217–2223): - `mavericks_add_updater_app()` self-fetches the Sparkle framework at configure time; signing/appcast use the shared `sign_and_appcast.sh`. **The signer is per-host, and signing may run on Linux.** With no `--signer` it takes `ed25519-sign`
- `sparkle-updater:19` (lines 2224–2228): - **The app's `Info.plist` is refreshed on every build**, from the configured `<short>-updater-Info.plist`, by a target the updater depends on. The version lives only there, not in the executable, so when the copy ran only on relink, a rebu

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
