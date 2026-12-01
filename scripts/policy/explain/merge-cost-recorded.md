# merge-cost-recorded

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/lipo-merge-tree.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-toolchain-one-product-default-target-10-9-x86-64:6 (320–323)

Binding: Finding:  merge-equivalence and merge-cost-recorded: compare installed bin between last pkgs; report backend cost and gate only >6h; build-equivalence compares merged x86_64 to last 10.9-hosted release.

> - **The proofs a merge needs, before it ships:** a diff of the installed `bin/` between the two
>   pkgs of the family's last release; a report of what the AArch64 backend costs the x86_64 slice in build time and size (a
>   report, not a gate, unless it breaks the 6-hour job cap); and `build-equivalence.sh` comparing the
>   merged x86_64 slice with the family's last 10.9-hosted release.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
