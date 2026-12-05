# notes-three-boundaries

State: implemented for a selected Sparkle release with a supported local shared publisher.

Runner: `scripts/policy/notes-boundaries.sh`. Tier: operation.

Run the verifier against a tracked release workflow with a supported
local shared publisher and the selected release body and Sparkle
appcast from a built distribution.

```sh
sh scripts/policy/notes-boundaries.sh --root ROOT \
  --entry .github/workflows/release.yml --dist DIST \
  --notes RELEASE_NOTES.md --appcast PRODUCT.xml --version VERSION --out REPORT
```

The source verdict checks that the direct generator feeds the selected
local publisher and the required appcast command. The publisher verdict
runs the normal exact-version release body checker. The artifact verdict
reads the staged appcast and applies the same rendered Markdown and
description comparison used by artifact conformance. The source-selected
filenames must match the measured files. A blocked remote publisher or
missing measured artifact remains visible alongside the other verdicts.
The report identifies the observed source snapshot and both artifact
digests for review.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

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

### consolidation-backlog:12 (3960–3964)

Binding: Finding:  notes-generator-only/notes-layout/artifact-coherent: completed three independent release-note layers, retain wiring/body/appcast agreement.

> - [x] **The three enforcement layers** — gate (`check-family-conventions.sh` check 14: does a repo's
>       PR actually wire `release-notes.sh`), publisher (`check-release-notes.sh` inside
>       `publish-release.yml`: does the body about to publish have the family shape), conformance
>       (`check-artifact-conformance.sh`'s `notes` check: does the appcast agree with the body) — done
>       2026-09-12. See Release notes, "Three enforcement layers", above

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
