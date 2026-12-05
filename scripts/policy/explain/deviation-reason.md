# deviation-reason

State: implemented for authored conformance declarations. Tier: checkout.

The shared local and CI checkout command reads the frozen `INGREDIENTS.md`
through the same parser as package and compatibility checks. It refuses
declarations with no written reason, including punctuation-only placeholders
and structured records that supply a locator without an explanation.
Reviewers judge the merits of the stated reason.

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
