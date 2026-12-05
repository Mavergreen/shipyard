# self-policy-tested

State: implemented for the Shipyard checkout.

Runner: `shipyard-check` uses `scripts/policy/rules/self-policy.sh`. Tier: checkout.

The native verifier requires Shipyard's release workflow to wait for the
same-commit Linux suite. That job must run both the checkout policy and the
legacy family-conventions gate from its own tracked checkout. The existing
self-check fixture exercises the checkout gate against Shipyard itself.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:62 (3535–3538)

Binding: Finding:  self-policy-tested: shipyard itself satisfies each convention it exports; gate early-exit without release workflow had hidden defect.

> **shipyard must satisfy every convention it exports.** It could not before it had a `release.yml` of
> its own — the gate exits early in a repo with none — which is how a defect in check 7d stayed
> invisible in the one repo whose files contain example `cmake … -B` command lines, until it reddened
> two consumers within the hour it shipped.

Run `shipyard-check --list` for the current registry state.
