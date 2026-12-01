# self-policy-tested

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/policy/evaluate.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:62 (3503–3506)

Binding: Finding:  self-policy-tested: shipyard itself satisfies each convention it exports; gate early-exit without release workflow had hidden defect.

> **shipyard must satisfy every convention it exports.** It could not before it had a `release.yml` of
> its own — the gate exits early in a repo with none — which is how a defect in check 7d stayed
> invisible in the one repo whose files contain example `cmake … -B` command lines, until it reddened
> two consumers within the hour it shipped.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
