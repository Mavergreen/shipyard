# version-derived

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/release-version.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `versioning:1` (lines 780–780): ## Versioning
- `versioning:2` (lines 782–792): **Each product declares exactly one scheme, and its version is derived, never chosen.** INGREDIENTS.md's `## Versioning` holds `- <scheme>`, or `- <short>: <scheme>` per product when products version separately (golang's lines); `port` and 
- `versioning:3` (lines 794–797): At package time, conformance holds the version to the declared scheme's shape (`versioning.sh --shape`; the version is the tag, with or without its `v`): the scheme of each product the release's manifests name, else any declared scheme. A r
- `versioning:4` (lines 799–799): | Scheme | Form | Deriver | What moves N or the date |
- `versioning:5` (lines 800–800): |---|---|---|---|
- `versioning:6` (lines 801–801): | `port` | `<upstream>-mavericks.N` | `version.sh` in the mode the release uses, via `release-version.sh` | N resets to 1 when the upstream moves; `auto` keeps the current N, `local` (a `local_release` dispatch) cuts max N+1 |
- `versioning:7` (lines 802–802): | `self-upstream-date` | `YYYYMMDD.N` | `self-upstream-version.sh` | the date is the UTC day own code last changed, never before the last tag's, and N restarts at 1 with it; an ingredient-only release, or own code last changed on or before 
- `versioning:8` (lines 803–803): | `semver` | `vX.Y.Z` or `X.Y.Z` | the newest semver tag, stepped | the step the version's notes declare in `kind` (see "Release notes") |
- `versioning:9` (lines 804–804): | `date-semver` | `v0.0.YYYYMMDD.N` (dimmit) | `self-upstream-version.sh --prefix v0.0.` | as `self-upstream-date` |
- `versioning:10` (lines 805–805): | `counter` | `vMAJOR.MINOR.N` (shipyard's `v1.0.N`) | the last tag's N+1 | N counts releases; MAJOR.MINOR move only by editing the upstream file |
- `versioning:11` (lines 807–812): - **A push that ships nothing does not publish.** When everything changed since the last release tag is top-level `*.md`, `tests/**`, `release-notes/**` or a `- self-upstream-exclude:<glob>` path, `check-release-version.sh --shipping` print
- `versioning:12` (lines 813–816): - **`counter`: two quick pushes can derive the same N.** Both runs see the same last tag; the later one is refused at publish (the tag exists), and the next shipping push releases both changes under the next N. Notes committed under the ref
- `versioning:13` (lines 817–819): - A mislabeled published release is accepted as-is; the next version is whatever the deriver prints (container-tools continues at 20261025.20). No recovery rewrites history; no notes are back-filled. Revisit if a mislabel breaks a consumer'
- `versioning:14` (lines 820–821): - No grandfather list: adoption is a flag-day wave (2026-11-25), and a repo not yet adopted cannot publish until it does. Revisit if a wave cannot finish the day it starts.
- `versioning:15` (lines 822–824): - Revisit when a product's versioning fits no declared scheme (add the scheme, never an exception), or when `kind` misclassifications mislead users about compatibility often enough to warrant a human gate for `major`.
- `family-conventions-checked-not-just-written-down:43` (lines 3396–3396): | **40b.** `release.yml` calls `release-version.sh` and none of `resolve-version.sh`, `self-upstream-version.sh`, `shipyard-version.sh` or `version.sh` on a non-comment line. No deviation or grandfathered line excuses it | A version compute

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
