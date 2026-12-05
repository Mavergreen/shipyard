# requires-on-host

State: implemented through the shared product stage and final package
conformance. The generated preinstall applies each host requirement on
the matching boot host or any alternate target volume. Final conformance
reads the installed manifest and requires a supported architecture, a
different registered product, and an orderable minimum if one is given.

Implementation: `scripts/stage_product.sh` and
`scripts/check-artifact-conformance.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-toolchain-one-product-default-target-10-9-x86-64:8 (332–338)

Binding: Finding:  requires-on-host: repeatable x86_64/arm64 ARCH:registered SHORT, no self or duplicate plain require, deviations scoped; use hw.optional.arm64 on /, enforce other target volumes, Linux ignores Mac requirement. Inspect exact off-root meaning in existing rule.

> **A requirement can hold on one host arch only.** `stage_product.sh --requires-on-host
> ARCH:SHORT[>=V]` (repeatable; ARCH is `x86_64` or `arm64`) is `--requires` for that arch: swift's
> toolchain requires `swift-runtime` on x86_64, where 10.9 has none. The preinstall enforces it on any
> target volume other than `/`; on `/`, `hw.optional.arm64` decides the host arch, never `uname -m`,
> which Rosetta answers. A Linux install never takes a Mac host's requirement. SHORT may not also be a
> plain `--requires`. Conformance check `requires-on-host` fails an ARCH other than those two, an
> unregistered SHORT, or the product itself; a deviation can excuse it.

### stage-product-sh-the-one-way-to-get-install-scripts:5 (3077–3087)

Binding: Finding: install-requires/requires-on-host: require distinct registered nonself product, reject invalid/unorderable minimum at staging, shared comparator; stage-only requirements not manifest; host-specific requirements and slim globs have separate rules.

> `--requires` replaces a hand-written "is product X installed?" or "is it new enough?" check in a
> preinstall hook: 1password once checked for Porthole and Container Tools, signal-desktop only for
> Porthole, and Porthole for nothing, and the three drifted. Each `--requires <short>` must name a
> different, registered product (`scripts/product-names`); an unregistered or self-naming
> `--requires` fails staging (exit 2). A minimum (`--requires container-tools>=20261019.1`) is
> compared by `scripts/lib/vercmp.sh`, the family's one comparator, which the preinstall carries
> inline; a minimum it cannot order (empty, `1.0-rc1`, `abc`) fails staging (exit 2). It does no
> old-layout detection, and is stage_product-only: it never reaches `render-manifest.sh` or the
> manifest. `--requires-on-host ARCH:SHORT[>=VERSION]` is the same requirement for one host arch, and
> `--slim-host GLOB` names the host payload slim may thin; both are in "The toolchain: one product,
> default target 10.9 x86_64".

### where-a-product-may-install:15 (3177–3177)

Binding: Finding: requires-on-host: manifest entries valid arch and registered nonself product, exception pkg filename.

> | `requires-on-host` | every manifest `requires-on-host` entry names `x86_64` or `arm64`, and a product the registry names that is not the manifest's own (see "The toolchain: one product, default target 10.9 x86_64") | the pkg filename |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
