# intree-tracked

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/assert-tree-clean.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:83 (3626–3627)

Binding: Finding:  intree-tracked: allowlist must be Git tracked, untracked ignored with warning.

> - The file must be **tracked by git**. An untracked one is ignored — with a warning — because an
>   allowlist a build step wrote for itself is not a reviewed allowlist.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
