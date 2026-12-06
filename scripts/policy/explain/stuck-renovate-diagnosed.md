# stuck-renovate-diagnosed

State: implemented for the verified scope of a supplied Fleet report.

For Fleet builds that include an attributed blocker, pass the JSON report to
`sh scripts/policy/remote.sh attention-report --repo OWNER/NAME --finding renovate-diagnosis`.
The Shipyard report retains the proposed next step for a named Renovate pull
request with a confirmed head and base. A failed check or a check awaiting
workflow approval also supplies the GitHub check ID, name, conclusion and
check head. The receiver requires the check head to match the pull request head.
A diagnosis displays the name and outcome from that typed check evidence. The
supplied suggested next step is retained for review. The checked repository
and pull request totals must support the selected findings.
A confirmed merge conflict may coexist with unproven checks. A legacy report
without the typed provider record remains blocked. The adapter binds the
supplied report bytes and the pull request URL and grants no execution authority.
The published Fleet producer and the causes of specific Pins Bot or code
failures still need separate evidence.

Existing or intended home: `fleet:attention`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### before-you-plan-or-execute-open-issues-and-pull-requests:6 (3363–3364)

Binding: Finding:  stuck-renovate-diagnosed: identify failing check/conflict/bot/code blocker and suggest fix.

> - **A Renovate PR is not going to clear itself** (a failing required check, a merge conflict, a pins-bot
>   step that cannot run, an update that needs a code change): say why, and suggest what to do about it.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
