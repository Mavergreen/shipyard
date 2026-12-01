# deviation-reason

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/policy/decisions.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### mavergreen-project-conventions:3 (14–16)

Binding: Match family conventions unless upstream/product genuinely differs; document that reason in the decision comment or PR.

> **Core rule: match the family unless the upstream or product genuinely differs — and when you deviate,
> say so in a comment or PR describing why.** A silent deviation reads as a mistake; a documented one reads
> as a decision.

### new-project-checklist:8 (3838–3838)

Binding: Finding:  source-verified/deviation-reason: choose strongest upstream verification and document deviations from sibling.

> 7. Choose the upstream-verification method; note it if it deviates from a sibling.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
