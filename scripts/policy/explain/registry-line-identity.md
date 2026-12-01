# registry-line-identity

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/product-name.sh`. Tier: checkout.

Source obligations (frozen skill at 49620af0):

- `short-names-the-registry:1` (lines 2855–2855): ### Short names: the registry
- `short-names-the-registry:2` (lines 2857–2885): **Every product has a short name, registered once, family-wide, in shipyard's `scripts/product-names`** — one line, `<short name> <pkg identifier> <repo>`. It names the product's directory and is what people type (`mavergreen select go go12

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
