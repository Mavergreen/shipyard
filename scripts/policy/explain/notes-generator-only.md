# notes-generator-only

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/release-notes.sh`. Tier: operation.

The native `model.sh notes-transfer` report ties the direct notes generator
and its literal output to one required upload job and the same-run download
in the tracked shared publisher. It verifies each intervening command against
supported read-only operations or tracked shared helpers and checks that every
publication attempt uses the selected notes path. The scaffold route can use the runner temporary
directory when the generator and upload resolve the same path and the
generator runs on the publishing condition. For remote reusable workflows,
the report can show the known generator and upload while publisher verification
remains blocked. The report covers source routing.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### version-scaffolding-shared-wrapped:2 (1490–1493)

Binding: Finding: version-wrapper/msc-template: shared implementations, thin repo wrappers and product noun only local; RULING current byte-identical msc template and launcher discovery supersede stale CMake user registry discovery; current direct generator replaces old notes wrapper for new workflow callers only, wrapper retained for compatibility/tests. Adjudication: Use the current byte-identical msc launcher discovery, not the retired CMake user registry. Keep version wrappers; new workflow notes callers invoke the generator directly, retaining the old notes wrapper for compatibility only.

> - **`version.sh`, `lib.sh`, and `release-notes-file.sh` live in shipyard.** A repo carries only
>   thin wrappers: `build/msc.sh` locates the installed scripts (`$SHIPYARD_SCRIPTS` → CMake user package
>   registry → sibling checkout), and `build/version.sh` / `build/release-notes-file.sh` exec the shared
>   implementation. Only the product name passed to the notes builder is genuinely per-repo.

### release-notes:2 (1597–1600)

Binding: Finding: notes-generator-only/notes-only-declared: directly invoke release-notes.sh in release.yml; one generated file feeds appcast description and GitHub body.

> - **One generator, called directly: `$SHIPYARD_SCRIPTS/release-notes.sh`.** This is now the family
>   shape, not one option among several — every product repo and shipyard itself call it
>   straight from `release.yml`. It writes the ONE file that becomes both the Sparkle appcast
>   `<description>` and the GitHub Release body, so the two cannot disagree:

### release-notes:5 (1613–1619)

Binding: Finding: notes-generator-only: legacy release-notes-file wrapper remains for compatibility but product workflow callers must migrate to direct generator; retain shipyard historical/test references.

> - **`release-notes-file.sh` is now legacy — no product repo calls it.** It was kept as a thin
>   back-compat wrapper (positional `<TAG> <FULL_VERSION> [PRODUCT_NAME]`, `MAVERICKS_NOTES_LINE`
>   forwarded to `--line`) specifically so the repos still on the old signature would get the standard
>   body before each migrated. The per-repo migration (2026-09-12) converted every remaining caller to
>   the direct form above; a repo-wide grep across all 13 product repos finds zero callers of
>   `release-notes-file.sh` left (shipyard itself still references it — in the wrapper, its test, a historical comment in `check-shell-portability.sh`, and this doc — since it is not deleted; that is a separate decision). But a new or copied workflow that
>   calls it is drift, not precedent: write the direct call instead.

### release-notes:6 (1620–1622)

Binding: Finding: notes-generator-only: macho-tools explicitly excluded while it has no release infrastructure; revisit once actual release workflow exists.

> - **macho-tools is deliberately out of scope for this migration.** It has no release infrastructure at
>   all (no `release.yml`, no `.pkg`, no updater) to point at the generator; its own plan needs
>   correcting before any release-notes work applies to it.

### release-notes:31 (1772–1774)

Binding: Finding: notes-location/notes-generator-only: limits/install/usage belong in README, retired human-edit marker neither required nor written and body containing it refused.

>   Known limits, install steps and usage belong in the repo's README, not in a release. The human-edit
>   mark `<!-- edited by a human -->` is retired: `release-notes.sh` neither requires nor writes it, and
>   `check-release-notes.sh` still refuses a body that carries it.

### release-notes:48 (1911–1923)

Binding: Finding: notes-generator-only/notes-layout/artifact-coherent: three independent layers check generator wiring, publisher body shape, and shipped appcast/body equality; none substitutes for another.

> - **Three enforcement layers, because each catches what the others structurally cannot.** The **gate**
>   (`check-family-conventions.sh` check 14, on every PR) asks whether a repo's `release.yml` actually
>   calls `release-notes.sh` — wiring, checked before anything ships, where a human can still fix it
>   cheaply. The **publisher** (`check-release-notes.sh`, run from `publish-release.yml` at release time)
>   asks whether the body about to be published has the family shape, which the gate cannot see: a
>   workflow can be correctly wired and still hand the generator arguments that yield a malformed body.
>   The **conformance** check (`check-artifact-conformance.sh`'s `notes` check, at package time, see
>   "Artifact conformance" below) asks whether the Sparkle appcast's `<description>` and the GitHub
>   Release body actually agree, which neither the gate nor the publisher can see, since both run before
>   the appcast exists. Passing any two of these leaves a real gap: it is exactly how six products used
>   to publish "Automated release for Mac OS X 10.9 (Mavericks)." as their entire notes, tailscale shipped
>   an empty body, and a 10.9 user's update dialog could quietly show different words than the Release
>   page. Each layer sits at the one point in the pipeline where its failure is visible.

### family-conventions-checked-not-just-written-down:11 (3396–3396)

Binding: Finding:  notes-generator-only: check5 weak body wiring legacy retained for nonadopters but check14 supersedes generator wiring and rejects --generate-notes; preserve scoped legacy.

> | **5. (weak form)** some workflow mentions `publish-release.yml`, `--notes-file`, `body_path` or `--generate-notes`, on a non-comment line | Only asks whether *some* notes reached the release — an empty body ships unnoticed, as tailscale's did on every release. Kept for a repo that has not adopted `publish-release.yml`; superseded for wiring by check 14 below, which a `--generate-notes` repo now fails outright |

### family-conventions-checked-not-just-written-down:19 (3404–3404)

Binding: Finding:  notes-generator-only: check14 real noncomment generator call, no handwritten body or --generate-notes.

> | **14.** Some workflow calls `release-notes.sh` (not just names it) to build the body, on a non-comment line; the body is never hand-written into `RELEASE_NOTES.md`; no workflow passes `--generate-notes` | This is the check that replaced five hand-rolled shapes: six products published "Automated release for Mac OS X 10.9 (Mavericks)." as their entire notes — every release, including Renovate repackages whose only reason to exist was an ingredient bump — and tailscale published an empty body. Check 5 above only asks whether *some* notes reached the release; this asks whether they came from the one shared generator, checked on the PR, where a human can still fix it cheaply. The publisher (`check-release-notes.sh`, below) checks the body's SHAPE at release time — this checks the WIRING before that |

### new-project-checklist:5 (3824–3826)

Binding: Finding:  version-wrapper/notes-generator-only: build lib/version wrappers from shared family pattern, direct generator in release workflow; no new legacy release-notes-file wrapper.

> 4. `build/lib.sh` (`upstream_version()`), `build/version.sh` — copy from golang; call
>    `$SHIPYARD_SCRIPTS/release-notes.sh` directly from `release.yml` (see Release notes, above) — do not
>    copy `build/release-notes-file.sh`, which is legacy with zero product callers.

### new-project-checklist:10 (3850–3853)

Binding: Finding:  conventions-wired/tests-discovered/notes-generator-only: run family gate and shared suite in CI, gate checks listed constraints including generator body.

> 9. Call `check-family-conventions.sh` in CI, and run the suite with `run-repo-tests.sh`. The gate fails
>    on: no `concurrency:`; test files nothing runs; no `INGREDIENTS.md`; a Renovate key the preset
>    already sets; a release that publishes no notes body; a release body not built by `release-notes.sh`
>    (check 14 — `--generate-notes` no longer passes).

### consolidation-backlog:10 (3952–3953)

Binding: Finding:  notes-generator-only/notes-fail-closed: completed shared generator, gaps fatal rather than silently shortened body.

> - [x] One release-notes generator for the family (`release-notes.sh`), one shape, gaps fatal rather
>       than silent — done 2026-09-11

### consolidation-backlog:11 (3954–3959)

Binding: Finding:  notes-generator-only: completed direct product workflow migration, retain shared legacy wrapper and test for compatibility; new callers direct.

> - [x] Per-repo migration onto the generator (13 product repos plus shipyard itself, swift-runtime
>       first) — done 2026-09-12. Every `release.yml` in the family now calls `release-notes.sh`
>       directly; `release-notes-file.sh` is legacy, with zero product-repo callers (shipyard retains the
>       wrapper and its test until the wrapper is retired). See Release notes,
>       above, for the per-repo `--product`/`--line`/`--min-os` decisions this migration recorded and the
>       three generator defects it found and fixed

### consolidation-backlog:12 (3960–3964)

Binding: Finding:  notes-generator-only/notes-layout/artifact-coherent: completed three independent release-note layers, retain wiring/body/appcast agreement.

> - [x] **The three enforcement layers** — gate (`check-family-conventions.sh` check 14: does a repo's
>       PR actually wire `release-notes.sh`), publisher (`check-release-notes.sh` inside
>       `publish-release.yml`: does the body about to publish have the family shape), conformance
>       (`check-artifact-conformance.sh`'s `notes` check: does the appcast agree with the body) — done
>       2026-09-12. See Release notes, "Three enforcement layers", above

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
