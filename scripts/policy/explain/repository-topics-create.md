# repository-topics-create

State: implemented through the shared setup command. `create-plan` validates the positional repository, description, kind and subjects and prints the exact topic request without invoking GitHub. `create` uses the same plan and verifies those topics after creation. The setup command still requires authorization for the named repository before its mutating form is used.

Contract: Create NAME DESCRIPTION KIND SUBJECT... validates intent and topic set before creating the public repository, adding the family topics while preserving existing setup settings/authority.

Intended home: `scripts/setup-family-repo.sh`.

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

### repository-topics:8 (3804–3809)

Binding: Create validates kind/subjects+family before creation; settle reads topics and names corrective gh command on failure; audit reuses one enumeration. Preserve warning-only subject absence and source revisit conditions.

> `create` takes the kind and the subjects and adds the family topics, refusing before it creates
> anything when the set breaks the rule. `settle` ends by reading the repo's topics and exits 1, naming
> `gh repo edit Mavergreen/NAME --add-topic ...`, when they break it. `audit-repo-settings.sh` reports
> every repo whose topics break it, from the one `gh repo list` it already makes. **Revisit when** a
> repo fits no kind, or two kinds equally (add a kind, or split the repo), or when GitHub's own topic
> search shows the family topics are not the ones people use.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
