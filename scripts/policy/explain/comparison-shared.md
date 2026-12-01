# comparison-shared

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/release-notes.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `release-notes:44` (lines 1848–1862): - **REQUIRED: a self-upstream release says why it was cut**, mirroring a port's repackage wording: `- First release of <product> <version>.` with no earlier release; for a `YYYYMMDD.N` version on the same date as the previous one, `- Rebuil
- `release-notes:45` (lines 1863–1876): - **A self-upstream repo gets a real baseline too, via `--tag-glob`.** `previous-release-tag.sh`'s default glob is `*-mavericks.*`, which never matches a self-upstream repo's own tags — shipyard (`vX.Y.Z`), porthole (`YYYYMMDD.N`), magic-tr
- `release-notes:46` (lines 1877–1885): - **A pin that stops being a literal is still a real ingredient — just no longer a movable one.** swift-runtime's `build.sh` pin `SWIFT_TAG` used to be a literal `KEY=VALUE` line and is now a DERIVED expression (`SWIFT_TAG="swift-${SWIFT_VE
- `release-notes:47` (lines 1886–1895): - **Every gap is FATAL, and names its cause.** Notes used to be prose that must never fail a release, so every generated fragment was appended with `|| true` and `2>/dev/null` — which meant a broken hook, an unreadable pin, or a shallow che
- `release-notes:48` (lines 1896–1908): - **Three enforcement layers, because each catches what the others structurally cannot.** The **gate** (`check-family-conventions.sh` check 14, on every PR) asks whether a repo's `release.yml` actually calls `release-notes.sh` — wiring, che
- `release-notes:49` (lines 1909–1917): - **`check-release-notes.sh <file> <version>`** is the publisher's shape check: a title naming this exact version, a `### What changed`, no empty section, a non-empty body. **A leading `v` is not part of the version** — shipyard tags `v1.0.
- `release-notes:50` (lines 1918–1922): - **`comparison_key()` in `lib/vercmp.sh` (sourced by `lib.sh`) is the one Sparkle-comparable-version derivation** (`-mavericks.N` and `-mavergreen.N` → `.N`, and OpenSSH-portable's `9.9p2` → `9.9.2`), now shared by `gen_appcast.sh` and `pr
- `sparkle-updater:24` (lines 2267–2275): - **A menu/systray "Check for Updates" MUST launch the updater via LaunchServices, not fork+exec.** Run `/usr/bin/open "/Library/Application Support/Mavergreen/<short>-updater.app" --args --user`, NOT `NSTask`/`exec.Command` on the executab
- `sparkle-updater:25` (lines 2276–2283): - **The Sparkle comparison version must be dotted-numeric AND monotonic — the shared derivation makes it so; never hand-roll it per product.** `SUStandardVersionComparator` only totally orders `X.Y.Z.N`, and it reads the `-mavericks.N` suff
- `sparkle-updater:26` (lines 2284–2284): - `-mavericks.N` → `.N` (the packaging axis);
- `sparkle-updater:27` (lines 2285–2287): - a **monotonic** in-version patch letter → `.` — the only one in the family is OpenSSH-portable `X.YpZ` → `X.Y.Z` (`p2` is *newer* than `p1`, so `9.9p2` → `9.9.2` is order-preserving, and `9.9p2 < 9.10p1` stays `9.9.2 < 9.10.1`);
- `sparkle-updater:28` (lines 2288–2291): - the result must be purely dotted-numeric, or the appcast step **fails closed**. Most upstreams need no special case: semver (`1.26.5`), bare date (`20260727`), and self-upstream dates/semver are all already dotted-numeric — variable lengt
- `sparkle-updater:29` (lines 2292–2298): - **Adding a new non-numeric upstream shape:** put the transform in the shared derivation (both files, identically) — never in a product's build, or the appcast and the updater's `CFBundleVersion` drift. Fold in a separator ONLY if it is mo

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
