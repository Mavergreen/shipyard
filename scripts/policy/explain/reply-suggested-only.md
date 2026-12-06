# reply-suggested-only

State: implemented for the supplied Fleet draft report.

A supplied `mavergreen-fleet attention --json` report can be read with
`sh scripts/policy/remote.sh attention-report --repo OWNER/NAME < attention.json`.
The Shipyard report binds the original input bytes and the exact repository
item URL and preserves the draft for the maintainer. It carries no execution
authority. Missing drafts and unreadable observations remain blocked. The
adapter requires checked repository and issue totals consistent with the
selected drafts. Fleet reads pull request conversations through the issues
route, independently of its checked pull request count. Current GitHub observations and
published Fleet support depend on the producer. A draft is a record for the
maintainer to review, with any external sending subject to separate authority.

Existing or intended home: `fleet:attention`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### before-you-plan-or-execute-open-issues-and-pull-requests:5 (3361–3362)

Binding: Finding:  reply-suggested-only: propose reply for person waiting, never post it yourself absent explicit authorization.

> - **A person is waiting** (an issue or PR from someone, or a question in one): suggest a reply for the
>   maintainer to send. Never post it yourself.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
