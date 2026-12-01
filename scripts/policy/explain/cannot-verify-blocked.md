# cannot-verify-blocked

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/policy/evaluate.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:61 (3493–3501)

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
