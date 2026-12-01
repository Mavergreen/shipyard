# updater-launchservices

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `updater/main.m.in`. Tier: runtime.

Source obligations (frozen skill at 49620af0):

- `sparkle-updater:24` (lines 2267–2275): - **A menu/systray "Check for Updates" MUST launch the updater via LaunchServices, not fork+exec.** Run `/usr/bin/open "/Library/Application Support/Mavergreen/<short>-updater.app" --args --user`, NOT `NSTask`/`exec.Command` on the executab
- `sparkle-updater:25` (lines 2276–2283): - **The Sparkle comparison version must be dotted-numeric AND monotonic — the shared derivation makes it so; never hand-roll it per product.** `SUStandardVersionComparator` only totally orders `X.Y.Z.N`, and it reads the `-mavericks.N` suff
- `sparkle-updater:26` (lines 2284–2284): - `-mavericks.N` → `.N` (the packaging axis);
- `sparkle-updater:27` (lines 2285–2287): - a **monotonic** in-version patch letter → `.` — the only one in the family is OpenSSH-portable `X.YpZ` → `X.Y.Z` (`p2` is *newer* than `p1`, so `9.9p2` → `9.9.2` is order-preserving, and `9.9p2 < 9.10p1` stays `9.9.2 < 9.10.1`);
- `sparkle-updater:28` (lines 2288–2291): - the result must be purely dotted-numeric, or the appcast step **fails closed**. Most upstreams need no special case: semver (`1.26.5`), bare date (`20260727`), and self-upstream dates/semver are all already dotted-numeric — variable lengt
- `sparkle-updater:29` (lines 2292–2298): - **Adding a new non-numeric upstream shape:** put the transform in the shared derivation (both files, identically) — never in a product's build, or the appcast and the updater's `CFBundleVersion` drift. Fold in a separator ONLY if it is mo

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
