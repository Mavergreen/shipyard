# notes-required

State: implemented in the native release-version gate and shared publisher. Publishing requires committed note evidence or the scoped pins-only exception. When the body has been staged, publication also requires a nonempty notes artifact.

Existing or intended home: `scripts/check-release-version.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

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

### publishing-a-release:4 (1521–1522)

Binding: Finding: version-rechecked/notes-required: publisher rederives version at target commit and rejects mismatch or missing committed notes before upload.

>   `publish-release.yml` re-derives the version at the commit it publishes and refuses a mismatch, or a
>   version with no committed notes, before any upload.

### publishing-a-release:8 (1552–1556)

Binding: Finding: release-assets-complete/notes-required: artifact contains assets and nonempty RELEASE_NOTES.md; shared publisher regenerates SHA256SUMS and uses notes as release body.

> - Put the assets **and** `RELEASE_NOTES.md` in that artifact. The workflow regenerates `SHA256SUMS`
>   (so drop any local `shasum` step), uses the notes as the Release body, and **fails if the notes are
>   missing or empty**. An empty body is not a degraded release, it is the defect this removes: tailscale
>   shipped one on every release — including hand-tagged ones that had a committed notes file — and
>   swift-runtime set no body at all, because that wiring was per-repo.

### release-notes:17 (1698–1715)

Binding: Finding: notes-required/pins-only-notes: every publishing tag needs changes except actual pins-only (no own code, at least one tracked pin moved and generated notes explain it); precise path classes, port upstream distinction, action uses ref-only lines, non-ref workflow changes require notes, explicit pin deviations and revisit triggers.

>   **Every published version has `release-notes/<TAG>/changes/<slug>`**, at least one, checked by
>   `check-release-version.sh` in `version-check` and again in `publish-release.yml`. Only a run that
>   publishes needs them; a feedback push does not. The one exception is a **pins-only release**: since
>   the last release tag no own code changed (`own-code-pathspecs.sh`'s list, with the declared upstream
>   file excluded), at least one pin did (for `port`, `UPSTREAM_VERSION` and the declared upstream file;
>   `components/*/version`, `ingredients/**`, a declared-state file, an ingredient pin, a
>   `- pin:<glob>: <reason>` file, an action's ref), and the generated notes say what moved
>   (`### Build ingredients`, `### Pinned actions` or `- New upstream: `). `release-notes.sh` writes
>   `### Build ingredients` for every such pin but an upstream, with or without a repackage caller, so
>   `version-check` and the publish gate agree. A repo declares pins outside that list under
>   `## Conformance deviations` as `- pin:<glob>: <reason>` (shipyard: `scripts/*.pin`). Outside `port`,
>   `UPSTREAM_VERSION` is no pin: a `counter`'s line moves by a committed edit with notes. An action's
>   ref is a step's or job's `uses: OWNER/REPO[/PATH]@REF` line under `.github/` whose `@REF` changed,
>   with at most its trailing `# VERSION` comment beside it; any other change under `.github/` needs
>   committed notes. A Renovate upstream bump, an ingredient's `.N+1` and an action's ref bump are this
>   case, covered by the generated notes. Committed notes are required whenever own code or packaging
>   changed. Revisit if generated notes mislead about what changed, or a ref bump that changes behaviour
>   users notice ships with no committed note.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
