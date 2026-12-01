# variant-inputs-agree

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-artifact-conformance.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### artifact-conformance-checked-at-package-time:9 (2594–2594)

Binding: Finding:  artifact-coherent/variant-inputs-agree: pkgs in release share version and variants agree on declared shared ingredients.

> | Neighbours | every `.pkg` of one release agrees on the version; **variants agree about their ingredients** |

### artifact-conformance-checked-at-package-time:14 (2617–2620)

Binding: Finding:  variant-inputs-agree: generate release asset build-info-<variant> from package-time key=value inputs, compare shared keys excluding variant/arch/prefix/pkg/identifier.

> **Record what a variant was built FROM.** `sh "$SHIPYARD_SCRIPTS/build-info.sh" dist/build-info-<variant>.txt
> key=value …` at package time, and ship it as a release asset. Conformance compares any key appearing in
> more than one variant, except those that are *supposed* to differ (`variant`, `arch`, `prefix`, `pkg`,
> `identifier`).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
