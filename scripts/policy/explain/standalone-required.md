# standalone-required

State: implemented. Conformance finds the standalone archive for each
registered product installed by a package and checks its version and measured
validation result. A product-specific grandfather record warns while the
archive is absent. Shipping the archive requires retiring that record. A
reasoned `no-standalone` exception records the scope when the product cannot
ship an archive.

Home: `scripts/check-artifact-conformance.sh`. Tier: artifact.
Fixture: `tests/artifact-conformance-standalone-test.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### standalone-archive:2 (2720–2725)

Binding: Finding:  standalone-required/standalone-shape: product pkg accompanied by short-version-macos-arch archive, single top directory with tree and apps, relative bin links, no manifest/updater/launchagent/install scripts; intended unpack-anywhere independence, later scoped requires qualify.

> **A release that publishes a product `.pkg` also publishes `<short>-<version>-macos-<arch>.tar.gz`**
> (`<arch>` is `universal`, `x86_64` or `arm64`, as the product ships): one top directory
> `<short>-<version>/` holding the product's tree, beside each app the product has (as
> `<short>-<version>/<Name>.app`, a `bin/` link into it relative), without a manifest, an updater, a
> LaunchAgent or install scripts. Unpacked anywhere, it needs nothing else from Mavergreen. Drydock
> shipped it first (0.6.3), and a user outside the family confirmed it works for them.

### standalone-archive:19 (2818–2822)

Binding: Finding:  legacy-grandfather-burndown/standalone-required: standalone repo/short grandfather line warns, ceiling tracked, remove on archive adoption by next release or Linux conversion whichever first.

> - **Adoption is grandfathered.** A `standalone <repo> <short>` line in `scripts/conventions-grandfathered`
>   turns the missing archive into a `::warning::`. Seeded 2026-11-22 with every registered product but
>   Drydock's; `MAX_STANDALONE` in `tests/check-family-conventions-7-test.sh` is the ceiling. A repo
>   deletes its line in the change that adopts the archive: at the product's next release or its
>   Linux-runner conversion, whichever comes first.

The checkout grandfather audit owns the adoption deadlines and registry ceiling.
