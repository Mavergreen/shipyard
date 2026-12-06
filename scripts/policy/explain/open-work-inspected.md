# open-work-inspected

State: implemented at the lifecycle preflight.

With a Fleet build that exposes `preflight`, the read-only command binds complete issue and pull request observations to the repository and revision. It excludes the Renovate Dependency Dashboard issue and surfaces each other open item for explicit review. A missing collection blocks preflight. A maintainer still decides each surfaced item's relevance and any response.

For releases without `preflight`, use the paginated, read-only GitHub CLI example in the guide. A failed page leaves the inventory incomplete. Fleet `attention` reports selected findings for review.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### before-you-plan-or-execute-open-issues-and-pull-requests:2 (3349–3351)

Binding: Finding:  open-work-inspected: when session starts and before superpowers planning/execution for pushed repo, list open issues excluding Dependency Dashboard and all PRs including Renovate.

> In a repo that has been pushed to GitHub, when a session starts, and again before planning or
> executing superpowers work in it, list its open issues (except Renovate's Dependency Dashboard) and its
> open pull requests, Renovate's included:

### before-you-plan-or-execute-open-issues-and-pull-requests:4 (3358–3359)

Binding: Finding:  open-work-inspected: tell maintainer each open item before starting; stuck Renovate is signal not backlog.

> Renovate pull requests should merge themselves; one that stays open is a symptom, not a backlog. For
> each item, tell the maintainer before starting the work:

### before-you-plan-or-execute-open-issues-and-pull-requests:7 (3365–3365)

Binding: Finding:  open-work-inspected: report other open items and relevance to work.

> - **Anything else open**: say what it is and whether it bears on the planned work.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
