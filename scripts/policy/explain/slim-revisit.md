# slim-revisit

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/mavergreen.sh`. Tier: runtime.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-toolchain-one-product-default-target-10-9-x86-64:14 (360–362)

Binding: Finding:  slim-revisit: preserve four triggers host/target inseparability, macOS runner economics, divergent target sets, release pkg storage limits.

> **Revisit when** a product's host and target files share paths so that no glob separates them (the
> slimming rule); GitHub changes macOS runner availability or pricing; a toolchain's slices cannot share
> a target set; or storage limits bite on per-release pkgs.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
