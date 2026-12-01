# single-resolved-product

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/fetch_clang22.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `one-copy-of-a-product-per-build:1` (lines 2052–2052): ### One copy of a product per build
- `one-copy-of-a-product-per-build:2` (lines 2054–2062): When two copies of one Mavergreen product are both visible to a build, the build uses only the copy its pins chose. A product never stacks with another copy of itself. A product that detects a second copy fails loudly and names the fix; it 

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
