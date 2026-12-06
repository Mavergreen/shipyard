# exception-scoped

State: implemented in artifact conformance. The shared parser
requires meaningful scopes and reasons for identity and artifact
exceptions. The checker applies each declaration to its named check
and matching subject. An `install-path` glob matches the installed path,
while a `bundle-id` glob matches the measured bundle identifier.
For a third-party bundle that needs both exceptions, record both with
their separate reasons. The examples below illustrate the syntax.
Gate-only declarations retain their own scope and go through the
appropriate source checks.

Implementation: `scripts/deviations.sh` and
`scripts/check-artifact-conformance.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### artifact-conformance-checked-at-package-time:16 (2628–2628)

Binding: Finding:  exception-scoped: artifact deviations documented INGREDIENTS with reason and filename glob.

> **Deviations are declared in `INGREDIENTS.md`, with a reason, scoped to a filename glob:**

### artifact-conformance-checked-at-package-time:17 (2630–2634)

Binding: Finding: EXAMPLE deviation markdown canonical artifact-conformance-checked-at-package-time:16/:18; version glob covers only mirrored artifact, not others.

> ```markdown
> ## Conformance deviations
>
> - version:upstream-swift-*.pkg: mirrored verbatim from swift.org, so the version is upstream's own
> ```

### artifact-conformance-checked-at-package-time:18 (2636–2638)

Binding: Finding:  exception-scoped: scope exceptions to intended artifacts; no unintended blanket drift.

> Scoping is the point: swift-toolchain republishing swift.org's `.pkg` must not license the
> build-support tarball it *does* build to drift. An unscoped deviation quietly covers artifacts nobody
> meant to excuse.

### artifact-conformance-checked-at-package-time:19 (2640–2653)

Binding: Finding:  exception-scoped: preserve exact gate-only exception names and scopes, no wildcard for packager/macos-runner, bare on-target versus coverage part, staged-by excuses only 23, comments uses own unscoped parser; facts may carry entries but artifact checks consult own names, every reason required.

> **The same block, and the same parser (`deviations.sh`), covers twelve of the family-conventions
> checks, under thirteen names** — name the check and scope it to the file: `registry-read:<path>` (check
> 16), `msc-template:<path>` (check 17), `shipyard-cmake-only:<path>` (check 18), `rosetta:<path>`
> (check 25, "Rosetta", above), `renovate-path:<path>` (check 26) and `unpinned:<path>` (check 28), `packager:<path>` (check 35) and
> `macos-runner:<workflow file>:<job>` (check 36), the last two refusing a wildcard; and, for the whole repo, `artifact-conformance` (check 21), `product-layout` (checks 23 and 24), `pkg-builder-library` (checks 21, 24 and 29), `staged-by:<library>` (check 23 only) and a
> bare `on-target` (check 29, "Acceptance on real 10.9", above). `on-target:<part>` is the one scoped
> form no check acts on: it records a gap in the 10.9 job's coverage, and `deviations.sh` refuses a glob
> there, so it can never pass for the bare form. Check 15's `comments` is the exception: the gate reads
> it with its own pattern, not `deviations.sh`, and refuses any scope. All of these are gate-only.
> `artifact-facts.sh` puts every entry on the fact stream, and `check-artifact-conformance.sh` consults
> only its own checks' names there, so it neither rejects these entries nor checks them against
> anything a pkg carries. No `explain` entry or id list describes any of them; this paragraph and the
> checks table are the record. An entry with no reason **fails** regardless of which check declares it:
> an exception without one is indistinguishable from drift.

### where-a-product-may-install:2 (3161–3163)

Binding: Finding: install-path/exception-scoped: inspect actual expanded pkg payload and twelve identity/layout checks; deviations scoped and reasoned.

> **Everything a pkg installs says it is ours, and lands where the family puts things.** Read from the
> payload itself (`artifact-facts.sh` expands each pkg; a filename or a recipe is a claim, the payload
> is the fact), twelve checks, each excusable only by a scoped, reasoned deviation:

### where-a-product-may-install:19 (3195–3200)

Binding: Finding: EXAMPLE scoped install-path and bundle-id deviations canonical where-a-product-may-install:18 and :2; not literal universal exceptions.

> ```markdown
> ## Conformance deviations
>
> - install-path:Library/Extensions/*: 10.9 loads third-party kexts only from here
> - bundle-id:as.acidanthera.*: upstream's kext, shipped unmodified under upstream's identity
> ```

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
