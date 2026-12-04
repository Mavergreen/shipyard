# comparison-shared

State: implemented in the native notes renderer and Sparkle appcast generator. Both tag ordering and the appcast key use the same shell comparison key. An unavailable tag inventory aborts rendering.

Existing or intended home: `scripts/release-notes.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:45 (1878–1891)

Binding: Finding: notes-baseline/comparison-shared: generator derives self-upstream tag glob, no repo --tag-glob for notes; strip leading v only under tag-glob so default port tags do not collide.

> - **A self-upstream repo gets a real baseline too, via `--tag-glob`.**
>   `previous-release-tag.sh`'s default glob is `*-mavericks.*`, which never matches a self-upstream
>   repo's own tags — shipyard (`vX.Y.Z`), porthole (`YYYYMMDD.N`), magic-trackpad2 (`vX.Y.Z`) — so those
>   three used to get neither a compare link nor a `### Build ingredients` section, even where a real one
>   existed: porthole has four Renovate-tracked ingredient pins (skalibs, s6, the Debian base image,
>   xpra — see its `INGREDIENTS.md`) its own generated notes could never have named. `--tag-glob PATTERN`
>   takes a tag shape verbatim instead of the `<upstream>-mavericks.*` shape every ported repo carries.
>   **No repo passes it for notes**: `release-notes.sh` derives the glob from the tag being published
>   (`v*.*.*` for `vX.Y.Z`, `[0-9]*` for porthole's `YYYYMMDD.N`) and calls `previous-release-tag.sh`
>   itself, so all three got a baseline with no per-repo change. The `--tag-glob 'v*.*.*'` you will find
>   in shipyard's own `release.yml` is a different caller — `assert_appcast_upgradeable.sh`. A leading `v` is
>   stripped ONLY under `--tag-glob`, never unconditionally — legacysupport carries a stray
>   `v1.5.2-mavericks.1` tag beside the real `1.5.2-mavericks.1`, and stripping `v` on the default path
>   would let the two collide.

### release-notes:50 (1933–1937)

Binding: Finding: comparison-shared: one comparison_key derives Sparkle-comparable mavericks/mavergreen suffixes and OpenSSH p revisions for both appcast and previous-tag baseline.

> - **`comparison_key()` in `lib/vercmp.sh` (sourced by `lib.sh`) is the one Sparkle-comparable-version derivation**
>   (`-mavericks.N` and `-mavergreen.N` → `.N`, and OpenSSH-portable's `9.9p2` → `9.9.2`), now shared by `gen_appcast.sh` and
>   `previous-release-tag.sh`. Its absence from the latter is why no openssh release ever listed a moved
>   ingredient — the appcast's `<sparkle:version>` folded `p2` and found a baseline; the notes generator's
>   own numeric comparison didn't, and silently found none.

### consuming-a-mavergreen-toolchain-auto-propagation:9 (2040–2058)

Binding: Finding: ingredient-changes-reported/comparison-shared/ingredient-tracked: notes show each changed pin and component/key, literal/removal/patch/blob distinctions, previous tags via portable ver_cmp and trigger-derived pin list minus own-upstream; same body appcast/release, globs must match. RULING blanket ingredient-notes || true is superseded by current generator/publisher fail-closed path; preserve identities, per-key/patch/blob and portable baseline clauses. Adjudication: Ingredient identities, per-key/patch/blob changes, portable comparison and caller-derived pin ownership are retained. The older blanket || true clause is superseded by current generator/publisher fail-closed validation.

> - **Say which ingredient moved.** A repackage exists to ship a new input, so its notes must name that
>   input — "rebuilt with the current ingredients (see components/)" tells a reader nothing.
>   `ingredient-notes.sh <prev-tag> <pin>...` renders `- **name**: old -> new` for whole-file pins,
>   per-key bullets for `KEY=VALUE` pins (literals only — a rewritten `$(...)` is a code change, not an
>   ingredient change — and it reports keys that were *removed*), subject + `+N/-M lines` for `*.patch`
>   pins (a patch is baked into the product, and a byte count says nothing about one), and a size delta
>   for other opaque blobs. A pin under `components/<name>/` is **always** prefixed with its component
>   name (`- **golang / REF**: …`), never only when this run happens to be ambiguous: those files share
>   one set of key names (`REPO`/`REF`/`DIGEST`/`BASE`), so a bare `REF` bullet that reads fine today is
>   silently misattributed the day a second component moves in the same release.
>   `previous-release-tag.sh` supplies the baseline (ordering by `lib.sh`'s `ver_cmp`, so 1.102.0 >
>   1.98.8 and N=10 > N=9 — **not `sort -V`**, which 10.9's BSD sort does not have: with `-V` the script
>   worked in CI and died on the platform the family targets) and
>   `ingredient-pins.sh` the pin list — **derived from the caller's own `paths:` minus
>   `own-upstream-paths`**, so the repackage trigger and the notes cannot drift. Append the section to the
>   notes file and publish that ONE file as both the appcast `--notes-file` and the Release `body_path`
>   (an empty Release body is easy to ship without noticing — tailscale did, for every release).
>   `check-ingredient-pins.sh` in CI fails a declaration whose globs match nothing. Notes are prose:
>   every call site uses `|| true`, but warn on stderr rather than dropping the section in silence.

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

### sparkle-updater:26 (2299–2299)

Binding: Finding: comparison-shared: map -mavericks.N to .N for packaging axis.

>   - `-mavericks.N` → `.N` (the packaging axis);

### sparkle-updater:29 (2307–2313)

Binding: Finding: comparison-shared/comparison-monotonic: add nonnumeric transforms to both shared derivations identically; only monotonic suffix joins, prereleases require explicit lower ordering not naive dot join.

>   - **Adding a new non-numeric upstream shape:** put the transform in the shared derivation (both files,
>     identically) — never in a product's build, or the appcast and the updater's `CFBundleVersion` drift.
>     Fold in a separator ONLY if it is monotonic (a higher suffix = *newer*, like `pN`). A **non-monotonic**
>     prerelease suffix (`-rc1`, `beta` — the suffix means *older* than the release) must NOT be dot-joined
>     (`1.2.3rc1` → `1.2.3.1` would sort ABOVE `1.2.3`); leave the fail-closed check to force an explicit
>     decision (e.g. map the prerelease into a lower band like `1.2.2.9001`). The fail-closed gate is the
>     point — it catches exactly the "compares EQUAL / compares backwards" bugs before they ship.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
