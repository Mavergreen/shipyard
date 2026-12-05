# transition-plan-current

State: implemented for source-declared temporary compatibility decisions.
The checkout gate compares the exit plan's accepted digest with both the
reviewed decision and the current tracked source. A changed patch requires
review before its earlier plan can be accepted again.

Existing or intended home: `scripts/policy/decisions.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-transitional-decision-without-an-exit-task-is-a-permanent-one:6 (3241–3242)

Binding: Finding:  transition-plan-current: put exit task in plan, not only review.

> - **Put it in the plan, not only in the review.** Reviews are read once;
>   plans are executed.

### a-transitional-decision-without-an-exit-task-is-a-permanent-one:7 (3243–3246)

Binding: Finding:  transition-plan-current: later plans inspect actual implementation, not assume prior transitional state is complete; whole-branch review catches drift.

> - **A later plan that assumes the transitional thing is finished is the
>   failure mode.** The follow-up plan here was written against what the CLI was
>   *specified* to be rather than what it *was* — and only a whole-branch review
>   reading the actual code caught it.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
