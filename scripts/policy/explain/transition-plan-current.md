# transition-plan-current

State: implemented for declared, source-bound temporary decisions.
The checkout gate compares the exit plan's accepted digest with both the
reviewed decision and the current tracked source. A changed implementation
requires review before its earlier plan can be accepted again. When the
tracked regular file named as an implementation transition's trigger is
present, the gate fails with the exact task name. A reviewer verifies the
new implementation and resolves the temporary decision.

The ordinary local and reusable CI conventions gate applies the same
rule when the checkout declares a compatibility decision, an
implementation transition or an exit plan. Keep the plan in tracked
`transition-exits.tsv` with its matching decision. An absent, stale
or due exit blocks the gate.

When the source includes `compatibility-decisions.tsv`,
`transition-decisions.tsv` or `transition-exits.tsv`, lifecycle preflight
includes the checked plan in the bound operation report. A missing, stale,
orphaned or due exit prevents readiness. The remote lifecycle adapter
carries that report through to its caller.

Implementation is in `scripts/policy/rules/transitions.sh`. Tier is checkout.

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
