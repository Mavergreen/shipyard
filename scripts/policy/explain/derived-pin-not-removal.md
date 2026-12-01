# derived-pin-not-removal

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

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
