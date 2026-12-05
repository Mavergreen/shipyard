# artifact-coherent

State: implemented at the artifact check and the shared release publisher.

`scripts/check-artifact-conformance.sh` measures package and appcast versions,
enclosure asset lengths, repository release URLs and the rendered notes in
the complete source-declared distribution. The publisher uses the literal
tag and the actual selected upload paths. It verifies checksums against those
assets after checking coherence and uses the selected release body for the
description comparison. A checked-out caller's committed scoped deviations
cover only the named findings and files, such as a mirrored upstream pkg.

When the publisher receives a release plan, before-sign evidence and final
evidence, it uses `release-final-observation.sh` to verify the producer's
distribution and checks its tag, repository and selected release body. The
package metadata and XML readers cover callers without that producer context.
`variant-inputs-agree` checks shared build ingredients. `notes-layout` and
`release-assets-complete` cover the body shape and publisher asset selection.

`tests/policy-publisher-artifact-coherence-test.sh` exercises real flat and
distribution packages, the appcast and notes, a scoped mirror exception and
checksum validation. `tests/policy-artifact-finalization-test.sh` exercises
the publisher's reuse of the source-bound before-sign and final evidence.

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

### artifact-conformance-checked-at-package-time:5 (2586–2589)

Binding: Finding:  artifact-coherent: package/appcast/checksums/tag must agree, independent checks do not prove cross-artifact coherence.

> It exists because every piece was already checked in isolation — the compat guard reads binaries,
> `set_install_floor` stamps a floor, `sign_and_appcast` signs, `publish-release` checksums — and
> **nothing asserted they agree with each other**. A release whose `.pkg`, appcast, checksums and tag
> disagree is incoherent however it was built.

### artifact-conformance-checked-at-package-time:8 (2593–2593)

Binding: Finding:  artifact-coherent: pkg/appcast/tag versions match; enclosure is published asset of real length in same release.

> | Itself | `.pkg` / appcast / tag versions match; the enclosure names a published asset at its real length, and points into THIS release |

### artifact-conformance-checked-at-package-time:9 (2594–2594)

Binding: Finding:  artifact-coherent/variant-inputs-agree: pkgs in release share version and variants agree on declared shared ingredients.

> | Neighbours | every `.pkg` of one release agrees on the version; **variants agree about their ingredients** |

### consolidation-backlog:12 (3960–3964)

Binding: Finding:  notes-generator-only/notes-layout/artifact-coherent: completed three independent release-note layers, retain wiring/body/appcast agreement.

> - [x] **The three enforcement layers** — gate (`check-family-conventions.sh` check 14: does a repo's
>       PR actually wire `release-notes.sh`), publisher (`check-release-notes.sh` inside
>       `publish-release.yml`: does the body about to publish have the family shape), conformance
>       (`check-artifact-conformance.sh`'s `notes` check: does the appcast agree with the body) — done
>       2026-09-12. See Release notes, "Three enforcement layers", above

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
