# source-verified

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/fetch_pinned_source.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### verifying-the-fetched-upstream-deviation-axis:2 (2066–2067)

Binding: Finding: source-not-vendored/source-verified: fetch upstream at build from pinned tag, not vendored; choose strongest verification available and document choice.

> Upstream source is **fetched by tag at build time, not vendored**. How you verify it depends on what
> upstream publishes — pick the strongest available and note the choice:

### verifying-the-fetched-upstream-deviation-axis:6 (2072–2072)

Binding: Finding: signer-pinned/source-verified: verify signature and signer identity when upstream signs artifacts.

> | signed artifacts | signature/identity (verifies a version that doesn't exist yet) | swift-toolchain → Apple installer signer |

### new-project-checklist:8 (3777–3777)

Binding: Finding:  source-verified/deviation-reason: choose strongest upstream verification and document deviations from sibling.

> 7. Choose the upstream-verification method; note it if it deviates from a sibling.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
