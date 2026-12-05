# manifest-roundtrip

State: implemented through product staging.

The stage operation renders after the updater is staged. The manifest
reader independently verifies all seven scalars before the candidate
becomes the staged manifest. A failed readback preserves a previously
verified manifest.

Implementation: `scripts/render-manifest.sh`. Tier: stage-product operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-manifest-product-mavergreen-plist:16 (2932–2934)

Binding: Finding:  manifest-outside-complete/manifest-roundtrip: render manifest last after updater staging and require each scalar roundtrips exactly.

> `outside` is read from whatever is staged when the manifest is rendered, which is why
> `stage_product.sh` renders it last, after the updater is staged. Every scalar value must read back
> exactly as written, or rendering fails: a manifest quietly missing its `name` is worse than a failed build.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
