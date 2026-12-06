# repo-create-approved

State: implemented for matching a supplied named creation decision to
the exact committed setup source and proposal.

`setup-family-repo.sh create-review NAME DESCRIPTION KIND SUBJECT...` produces
a read-only proposal with the exact name, description, topics, initial
settings and proposal SHA-256. The optional `create-reviewed SHA256 NAME
DESCRIPTION KIND SUBJECT...` entry point checks that the supplied arguments
and setup code still match the reviewed proposal before any provider call.
To validate a supplied decision locally, run
`sh scripts/policy/remote.sh create-eligibility --source-root DIR --source-revision SHA --maintainer LOGIN --maintainer-id ID -- NAME DESCRIPTION KIND SUBJECT...`.
The input starts with a tab-separated `schema` row naming
`shipyard-create-approval/v1`. Supply one `identity` row each for
`repository`, `source-revision`, `proposal-sha256`, `maintainer-login`,
`maintainer-id`, and `decision` with value
`approve-repository-creation`. Close the file with an `end` row
counting the six identity rows. The reporter checks the selected
expected values and compares the trusted setup and topic policy files
with the committed source.

The same review accepts an optional
`--provider-observation FILE` immediately before `--`. Use a retained
`mavergreen-fleet --json preflight --operation setup --repo Mavergreen/NAME --create-prerequisite`
report for that exact repository. The native review records source evidence,
authorization evidence and namespace evidence separately. Empty decision input
records pending authorization after confirming the source. The provider actor
identifies who made the lookup. The maintainer identity still comes from the
supplied decision. The composed review always reports blocked with no authority
to create a repository.

The resulting receipt labels the decision as supplied and carries
execution authority `none`. Authentic approval by the maintainer and
any GitHub creation remain subject to separate authorization.

Existing or intended home: `fleet:configure`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### creating-a-family-repo:2 (3751–3752)

Binding: Finding:  repo-create-approved: agent creates named repo only with specific maintainer permission and through shared setup script; session authorization and higher instructions apply.

> An agent may create the GitHub repo, with the maintainer's permission for that repo, and only
> through `scripts/setup-family-repo.sh`, so every repo starts with the same settings:

### creating-a-family-repo:3 (3754–3760)

Binding: Create uses NAME DESCRIPTION KIND SUBJECT..., validates topics before external creation, and preserves public/org-secret eligibility and all existing repository settings/authority.

> 1. `sh scripts/setup-family-repo.sh create NAME "DESCRIPTION" KIND SUBJECT...` makes
>    `Mavergreen/NAME`, empty and **public**, and writes the family's settings: issues and projects on,
>    wiki off, every merge method and auto-merge allowed, Actions' token read-only and unable to approve
>    pull requests, and its topics (see "Repository topics", below).
>    Public is not a preference: on the org's free plan an organization secret never reaches a private
>    repo, so a private product's `vm-test` gets an empty `MAVERICKS_VM_KEY` and its publish has no
>    `SPARKLE_PRIVATE_KEY` (python-315 and make, 2026-10-18).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
