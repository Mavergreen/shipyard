# comparison-monotonic

State: implemented by the release appcast gate. A supported feed must carry
the shared dotted-numeric key for the release. The gate checks that this key
strictly advances over the highest comparable previous release tag in the
selected line. It checks key agreement for a first release too.

Home: `scripts/assert_appcast_upgradeable.sh`. Tier: operation.
Fixtures: `tests/assert_appcast_upgradeable.bats` and
`tests/sparkle-comparison-key-test.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### sparkle-updater:25 (2291–2298)

Binding: Finding: comparison-shared/comparison-monotonic: shared numeric comparison derived identically appcast and updater CFBundleVersion, preserve human short string separately.

> - **The Sparkle comparison version must be dotted-numeric AND monotonic — the shared derivation makes
>   it so; never hand-roll it per product.** `SUStandardVersionComparator` only totally orders `X.Y.Z.N`,
>   and it reads the `-mavericks.N` suffix (or any stray letter) as EQUAL — so a same-upstream repackage
>   would be invisible to auto-update ("you're up to date"). The human string (`9.9p2-mavericks.3`) stays
>   in `<sparkle:shortVersionString>` / `CFBundleShortVersionString`; the *compared* value
>   (`<sparkle:version>` / `CFBundleVersion`) is derived to a numeric-only form by **both**
>   `scripts/gen_appcast.sh` and `MavericksSparkle.cmake`, which MUST stay identical (a mismatch means the
>   updater silently believes it's current). The derivation, in order:

### sparkle-updater:27 (2300–2302)

Binding: Finding: comparison-monotonic: OpenSSH pN maps to dotted component preserving ordering.

>   - a **monotonic** in-version patch letter → `.` — the only one in the family is OpenSSH-portable
>     `X.YpZ` → `X.Y.Z` (`p2` is *newer* than `p1`, so `9.9p2` → `9.9.2` is order-preserving, and
>     `9.9p2 < 9.10p1` stays `9.9.2 < 9.10.1`);

### sparkle-updater:28 (2303–2306)

Binding: Finding: comparison-monotonic: fail appcast if resulting comparison version not dotted numeric, variable component count allowed.

>   - the result must be purely dotted-numeric, or the appcast step **fails closed**.
>   Most upstreams need no special case: semver (`1.26.5`), bare date (`20260727`), and self-upstream
>   dates/semver are all already dotted-numeric — variable length is fine (a date is one component, semver
>   three). Only a **letter** needs a rule, and openssh's `pN` is the family's first.

### sparkle-updater:29 (2307–2313)

Binding: Finding: comparison-shared/comparison-monotonic: add nonnumeric transforms to both shared derivations identically; only monotonic suffix joins, prereleases require explicit lower ordering not naive dot join.

>   - **Adding a new non-numeric upstream shape:** put the transform in the shared derivation (both files,
>     identically) — never in a product's build, or the appcast and the updater's `CFBundleVersion` drift.
>     Fold in a separator ONLY if it is monotonic (a higher suffix = *newer*, like `pN`). A **non-monotonic**
>     prerelease suffix (`-rc1`, `beta` — the suffix means *older* than the release) must NOT be dot-joined
>     (`1.2.3rc1` → `1.2.3.1` would sort ABOVE `1.2.3`); leave the fail-closed check to force an explicit
>     decision (e.g. map the prerelease into a lower band like `1.2.2.9001`). The fail-closed gate is the
>     point — it catches exactly the "compares EQUAL / compares backwards" bugs before they ship.

Both the updater plist and appcast preserve the human version separately.
