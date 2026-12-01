# repo-public

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `fleet:configure`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### mavergreen-project-conventions:7 (54–59)

Binding: Organization secrets require public visibility; do not prescribe setup of or create shadowing repository secrets.

> **A repo has no secrets to set. Never list one as a setup or release step.** `SPARKLE_PRIVATE_KEY`,
> `MAVERICKS_VM_KEY` and `PINS_BOT_PRIVATE_KEY` are ORGANIZATION secrets, and every public Mavergreen
> repo already sees them; `gh api repos/Mavergreen/<repo>/actions/organization-secrets --jq
> '[.secrets[].name]'` shows it. Agents keep telling the maintainer to add them to a new repo; that is
> wrong. Never add a repo-level secret of those names either: it shadows the org one, so a key rotation
> would miss that repo. The repo must be public for them to arrive (see "Creating a family repo").

### multiple-upstream-lines:14 (965–966)

Binding: Finding:  org-secret-only/repo-public: org SPARKLE_PRIVATE_KEY already visible to public repo; no repo secret setup.

> 6. Nothing to set for `SPARKLE_PRIVATE_KEY`: it is an org secret every public repo already sees (see
>    Sparkle updater).

### sparkle-updater:4 (2145–2150)

Binding: Finding: org-secret-only/repo-public: SPARKLE_PRIVATE_KEY organization secret visible to public repos, private may list but receive empty; never configure or shadow repo secret.

> - **`SPARKLE_PRIVATE_KEY` is an ORGANIZATION secret, visible to every public Mavergreen repo: a new repo
>   sets nothing.** It keeps being listed as a per-repo setup step; it is not one. A private repo gets it
>   empty, on the org's free plan, though
>   `gh api repos/Mavergreen/<repo>/actions/organization-secrets --jq '[.secrets[].name]'` lists it all
>   the same: so check the repo is public (see "Creating a family repo"). Never add a
>   repo-level secret of the same name: it shadows the org one, so a key rotation would miss that repo.

### creating-a-family-repo:3 (3722–3727)

Binding: Finding:  repo-public/repo-create-approved: create empty public repo with issues/projects on, wiki off, all merge methods and automerge, Actions token readonly/no PR approval; org secrets require public.

> 1. `sh scripts/setup-family-repo.sh create NAME "DESCRIPTION"` makes `Mavergreen/NAME`, empty and
>    **public**, and writes the family's settings: issues and projects on, wiki off, every merge method
>    and auto-merge allowed, and Actions' token read-only and unable to approve pull requests.
>    Public is not a preference: on the org's free plan an organization secret never reaches a private
>    repo, so a private product's `vm-test` gets an empty `MAVERICKS_VM_KEY` and its publish has no
>    `SPARKLE_PRIVATE_KEY` (python-315 and make, 2026-10-18).

### creating-a-family-repo:7 (3744–3745)

Binding: Finding:  org-secret-only/repo-public: no repo setup for org Sparkle/VM/pins secrets, public access.

> 5. No secrets: the repo already sees the org's `SPARKLE_PRIVATE_KEY`, `MAVERICKS_VM_KEY` and
>    `PINS_BOT_PRIVATE_KEY`, because it is public. Do not tell the maintainer to set any.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
