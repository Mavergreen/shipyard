# product-disclaimer

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/render-manifest.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### product-naming:6 (764–768)

Binding: Finding:  product-disclaimer: retain unofficial-community-build/non-affiliation disclaimer; brand-forward name describes OS; nominative trademark distinctions contextual, not legal certification.

> "Mavericks" here is the **OS** (10.9), so "Mavericks Tailscale" = "the Mavericks build of Tailscale" —
> which helps rather than hurts on the trademark front; keep the "unofficial community build, not affiliated
> with <upstream>" disclaimer regardless. Where the product name is a third-party trademark used
> nominatively (Tailscale), this is fine; where you can't use the upstream noun at all (Docker → "Container
> Tools"), the descriptor already IS your name, so "Mavericks Container Tools" is simply your product line.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
