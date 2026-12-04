# intree-tracked

State: implemented in the shared post-build assertion.

Only committed regular allowlist bytes can authorize output paths. An untracked,
staged-only, or altered working allowlist cannot extend those permissions.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:83 (3626–3627)

Binding: Finding:  intree-tracked: allowlist must be Git tracked, untracked ignored with warning.

> - The file must be **tracked by git**. An untracked one is ignored — with a warning — because an
>   allowlist a build step wrote for itself is not a reviewed allowlist.
