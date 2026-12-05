# merge-cost-recorded

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/lipo-merge-tree.sh`. Tier: artifact.

The 89 corresponding Mach-O files under `bin/` in the released Clang
`22.1.8-mavericks.37` packages total 1,698,148,928 bytes on the x86_64 host slice
and 1,752,788,720 bytes on the arm64 host slice. Both build records name the
same x86_64 Mavericks default target. Measuring the backend cost requires two
x86_64 builds with the same inputs and opposite AArch64 backend settings, plus
the size and elapsed build time from each build.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-toolchain-one-product-default-target-10-9-x86-64:6 (325–328)

Binding: Finding:  merge-equivalence and merge-cost-recorded: compare installed bin between last pkgs; report backend cost and gate only >6h; build-equivalence compares merged x86_64 to last 10.9-hosted release.

> - **The proofs a merge needs, before it ships:** a diff of the installed `bin/` between the two
>   pkgs of the family's last release; a report of what the AArch64 backend costs the x86_64 slice in build time and size (a
>   report, not a gate, unless it breaks the 6-hour job cap); and `build-equivalence.sh` comparing the
>   merged x86_64 slice with the family's last 10.9-hosted release.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
