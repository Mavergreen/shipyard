# version-scheme

State: implemented in the native versioning reader used by release derivation and artifact checks. It reads exactly one section when present, validates one scheme per product and refuses invalid upstream paths. The publication gate requires a declaration for its product.

Package conformance checks a global declaration or the declarations for
manifest products. If none matches the shipped manifests, any declared
scheme can supply the shape. A stream with no versioning declarations
uses the shared port validator, which requires a nonempty upstream and
a terminal numeric `-mavericks.N` suffix. A recorded `scheme` deviation can
excuse a shape mismatch. The publishing version gate still requires its
product to declare a scheme.

Existing or intended home: `scripts/release-version.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:16 (182–193)

Binding: Moving @v1 is native Renovate-managed, not SHA/custom manager/marker/manual moves. Counter release publishes before fast-forward, requiring build/key scan/Linux tests; shipyard has no macOS/VM CI and required per-box maintainer release tests.

> - `@v1` is the **moving major tag**; Renovate's native github-actions manager tracks it — **no custom
>   manager, no SHA pin, no marker comment** for it. It moves **automatically**: shipyard's `release.yml`
>   runs on every push to `main`, derives the version with `scripts/release-version.sh` (shipyard declares `counter`:
>   `v1.0.N`, the last tag's N+1), publishes a GitHub Release for the immutable
>   `vX.Y.Z`, and fast-forwards `@v1` to that commit. So a shipyard change reaches consumers by **pushing
>   `main`** — never move `@v1` by hand, and there's no separate "publish" step to run.
>   **The fast-forward happens only AFTER publish succeeds**, and publish needs the build, the key scan
>   and the Linux suites (`linux`): `@v1` must never name a version that failed to release, because
>   fifteen repos would consume it within minutes of the move. shipyard runs no macOS job and no 10.9 VM
>   job: it is unlikely to break on 10.9, and a break is found quickly. Its tests that need a 10.9 box or
>   a modern Mac are listed in `tests/maintainer-tests`, by box, and run by hand: after a release that
>   changes the installer, the updater or the 10.9 path, run `sh scripts/maintainer-tests.sh BOX` on each box.

### versioning:2 (788–798)

Binding: Finding:  version-scheme: exactly one declared scheme per product and optional upstream file; version-derived: release-version once then distribute same result; version-linux-gate: Ubuntu version-check before macOS/publish, same mode, second check before upload; notes-required on publishing, no tag trigger.

> **Each product declares exactly one scheme, and its version is derived, never chosen.** INGREDIENTS.md's
> `## Versioning` holds `- <scheme>`, or `- <short>: <scheme>` per product when products version
> separately (golang's lines); `port` and `counter` may name their upstream file (`- <short>: port <file>`).
> `sh "$SHIPYARD_SCRIPTS/release-version.sh" --product <short> --mode "$(sh "$SHIPYARD_SCRIPTS/release-mode.sh")"`
> is the only source of a release's version: `release.yml` calls it once and passes the result to every
> job. Two gates run `check-release-version.sh`, with the same `--mode`: `version-check`, an ubuntu
> job that every macOS job and the publish job `needs:`, and `publish-release.yml` before any upload.
> Each refuses a version that differs from the derived one, naming the mode it derived under and the
> `--mode` to pass when the other mode derives the version given; a publishing run is also refused
> without committed notes (see "Release notes"). A version chosen by hand, a check that runs only on
> macOS, and a pushed tag as a trigger are what this forbids.

### versioning:3 (800–803)

Binding: Finding:  version-scheme: package shape checked per manifest product else any scheme, fallback port shape without declaration; scheme deviation may excuse invalid shape, declared scheme needs none.

> At package time, conformance holds the version to the declared scheme's shape (`versioning.sh --shape`;
> the version is the tag, with or without its `v`): the scheme of each product the release's manifests
> name, else any declared scheme. A repo with no `## Versioning` is held to `<upstream>-mavericks.N`.
> A declared scheme needs no `- scheme:` deviation; one still excuses a version its scheme refuses.

### versioning:6 (807–807)

Binding: Finding:  version-scheme/version-mode-shared: port upstream-mavericks.N, reset N=1 on upstream bump, auto retains N, local dispatch max N+1.

> | `port` | `<upstream>-mavericks.N` | `version.sh` in the mode the release uses, via `release-version.sh` | N resets to 1 when the upstream moves; `auto` keeps the current N, `local` (a `local_release` dispatch) cuts max N+1 |

### versioning:9 (810–810)

Binding: Finding:  self-upstream-date/version-scheme: date-semver v0.0.YYYYMMDD.N derives same date logic with prefix.

> | `date-semver` | `v0.0.YYYYMMDD.N` (dimmit) | `self-upstream-version.sh --prefix v0.0.` | as `self-upstream-date` |

### versioning:10 (811–811)

Binding: Finding:  version-scheme: counter vMAJOR.MINOR.N increments last tag N, major/minor only by upstream file edit.

> | `counter` | `vMAJOR.MINOR.N` (shipyard's `v1.0.N`) | the last tag's N+1 | N counts releases; MAJOR.MINOR move only by editing the upstream file |

### versioning:14 (826–827)

Binding: Finding:  version-scheme: no grandfather list; nonadopted repo cannot publish, flag-day wave and revisit stalled adoption.

> - No grandfather list: adoption is a flag-day wave (2026-11-25), and a repo not yet adopted cannot
>   publish until it does. Revisit if a wave cannot finish the day it starts.

### versioning:15 (828–830)

Binding: Finding:  version-scheme/semver-kind: add scheme rather than exception when none fits; revisit human gate for repeated misleading major kind.

> - Revisit when a product's versioning fits no declared scheme (add the scheme, never an exception), or
>   when `kind` misclassifications mislead users about compatibility often enough to warrant a human gate
>   for `major`.

### versioning:18 (857–857)

Binding: Finding:  version-scheme: self-upstream semver and date-semver forms refer to table :8/:9; avoid assigning port suffix.

> - **semver `vX.Y.Z`** and dimmit's `v0.0.YYYYMMDD.N` (`date-semver`): see the table above.

### artifact-conformance-checked-at-package-time:10 (2595–2595)

Binding: Finding:  version-scheme/identifier/bundle-id/launchd-label/install-path/manifest/base/sdk-pin/cxxabi-single: enforce declared version shape, family identifiers/layout/base order, archive floor10.9.5, pinned per-slice SDK and single C++ runtime; split into atomic contracts.

> | Siblings | the version has the shape of the scheme `## Versioning` declares (`<upstream>-mavericks.N` with none; see "Versioning"); pkg identifier, top-level bundle identifiers and launchd Labels under `dev.mavergreen.*`; installed files only where the family installs, with a manifest and the base component first (see "Install layout and identity", below); a product archive declares the 10.9.5 floor; every shipped Mach-O slice records its arch's pinned SDK (see "SDK pinning"); no shipped Mach-O carries or loads a second C++ runtime (below) |

### family-conventions-checked-not-just-written-down:42 (3427–3427)

Binding: Finding:  version-scheme: check40 requires exactly one valid scheme per product in Versioning section, no grandfather/deviation.

> | **40.** INGREDIENTS.md has a `## Versioning` section: one `- <scheme>` line (or `- <short>: <scheme>` per product) whose scheme is `port`, `self-upstream-date`, `semver`, `date-semver` or `counter`, read by `versioning.sh`; an unknown scheme, a malformed entry or no section fails. No deviation or grandfathered line excuses it | Which scheme a product follows was implied by the script its workflow happened to call, so nothing could say a release broke it: container-tools shipped own-code changes as `20261025.17` and `.19`. A declaration is what the gates compare a version against. See "Versioning", above |

### new-project-checklist:4 (3821–3823)

Binding: Finding:  version-scheme/upstream-pin/version-untracked/working-files-private: declare version scheme, bare upstream pin, ignore /VERSION and private superpowers/idea.

> 3. `INGREDIENTS.md` `## Versioning` declaring the product's scheme (check 40; see "Versioning");
>    `UPSTREAM_VERSION` (bare); `/VERSION` in `.gitignore`, and `.superpowers/` and `.idea/` there too (check 27;
>    see "Where superpowers working files go").

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
