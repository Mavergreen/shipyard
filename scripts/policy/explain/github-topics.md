# github-topics

State: implemented in the explicit remote tier.

The native remote audit sends the exact observed set to the published topic helper. Its combined verdict covers family, kind, topic validity and the organization profile exemption. A missing subject remains advisory. Unreadable or malformed observations block the audit. A list with repeated names is malformed.

Contract: Repository topics use the single published family/kind/subject/validity/exemption policy. GitHub holds actual sets; Fleet observes and repairs through the shared policy without a parallel vocabulary.

Intended home: `scripts/repo-topics.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### creating-a-family-repo:3 (3754–3760)

Binding: Create uses NAME DESCRIPTION KIND SUBJECT..., validates topics before external creation, and preserves public/org-secret eligibility and all existing repository settings/authority.

> 1. `sh scripts/setup-family-repo.sh create NAME "DESCRIPTION" KIND SUBJECT...` makes
>    `Mavergreen/NAME`, empty and **public**, and writes the family's settings: issues and projects on,
>    wiki off, every merge method and auto-merge allowed, Actions' token read-only and unable to approve
>    pull requests, and its topics (see "Repository topics", below).
>    Public is not a preference: on the org's free plan an organization secret never reaches a private
>    repo, so a private product's `vm-test` gets an empty `MAVERICKS_VM_KEY` and its publish has no
>    `SPARKLE_PRIVATE_KEY` (python-315 and make, 2026-10-18).

### repository-topics:2 (3785–3788)

Binding: GitHub holds topic state; one shared native helper defines and checks family/kind/subject rules. Subject preference is distinct from required-topic hard failures.

> **Every family repo carries GitHub topics that say it is ours, what kind of thing it is, and what it
> is**, so someone searching GitHub for a Mavericks build of a tool finds it. GitHub itself holds each
> repo's topics; shipyard holds only the rule, in `scripts/repo-topics.sh`, which prints the lists below
> and checks a repo's set.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
