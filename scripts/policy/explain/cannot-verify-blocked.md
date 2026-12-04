# cannot-verify-blocked

State: implemented in the native checkout evidence boundary.

Runner: `scripts/policy/rules/checkout-evidence.sh`. Tier: checkout.

The evaluator accepts only a completed nonempty frame of verdicts for the
invoked rule. It writes a blocked verdict with a remedy when a prerequisite or
runner result is unavailable. The checkout evidence rule also verifies that
at least one rule measured an applicable subject and no rule was blocked.
The checkout report gives the number of source subjects and verdicts.

Evidence: `tests/policy-checkout-evidence-test.sh` exercises public reports
with a forged summary, a remedy-free blocked record and a failed producer.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:61 (3525–3533)

Binding: Finding:  cannot-verify-blocked/producer-complete: unavailable prerequisites fail with remedy, report compared subjects not empty success, guard runtime patterns against empty glob alternative.

> **Cannot-verify is a FAILURE, never a pass.** Where a check needs something the environment may not
> have — a git checkout to ask what is tracked, `python3`, PyYAML — it fails and names what to install,
> rather than skipping. A gate that passes when it did not run is the exact rot the gate exists to
> prevent, and it is indistinguishable from a compliant repo in the log. The same rule applies to a
> check's *output*: an "ok" that also means "there were no records to compare" is a check nobody can
> trust the day the records stop shipping, so say what was compared. And **a pattern derived at runtime
> must be guarded against being empty**: a glob alternative built from an empty string — `*""*` —
> matches *every* string in every shell tested here, so one degenerate input turns the whole check into
> a silent no-op rather than a loud failure.

Run `shipyard-check --root ROOT` for checkout results.
