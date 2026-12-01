# repo-create-approved

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `fleet:configure`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### creating-a-family-repo:2 (3719–3720)

Binding: Finding:  repo-create-approved: agent creates named repo only with specific maintainer permission and through shared setup script; session authorization and higher instructions apply.

> An agent may create the GitHub repo, with the maintainer's permission for that repo, and only
> through `scripts/setup-family-repo.sh`, so every repo starts with the same settings:

### creating-a-family-repo:3 (3722–3727)

Binding: Finding:  repo-public/repo-create-approved: create empty public repo with issues/projects on, wiki off, all merge methods and automerge, Actions token readonly/no PR approval; org secrets require public.

> 1. `sh scripts/setup-family-repo.sh create NAME "DESCRIPTION"` makes `Mavergreen/NAME`, empty and
>    **public**, and writes the family's settings: issues and projects on, wiki off, every merge method
>    and auto-merge allowed, and Actions' token read-only and unable to approve pull requests.
>    Public is not a preference: on the org's free plan an organization secret never reaches a private
>    repo, so a private product's `vm-test` gets an empty `MAVERICKS_VM_KEY` and its publish has no
>    `SPARKLE_PRIVATE_KEY` (python-315 and make, 2026-10-18).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
