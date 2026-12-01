# stuck-renovate-diagnosed

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `fleet:attention`. Tier: remote.

Source obligations (frozen skill at 49620af0):

- `before-you-plan-or-execute-open-issues-and-pull-requests:1` (lines 3315–3315): ## Before you plan or execute: open issues and pull requests
- `before-you-plan-or-execute-open-issues-and-pull-requests:2` (lines 3317–3319): In a repo that has been pushed to GitHub, when a session starts, and again before planning or executing superpowers work in it, list its open issues (except Renovate's Dependency Dashboard) and its open pull requests, Renovate's included:
- `before-you-plan-or-execute-open-issues-and-pull-requests:3` (lines 3321–3324): ```sh gh issue list -R Mavergreen/<repo> --state open # ignore "Dependency Dashboard" gh pr list -R Mavergreen/<repo> --state open ```
- `before-you-plan-or-execute-open-issues-and-pull-requests:4` (lines 3326–3327): Renovate pull requests should merge themselves; one that stays open is a symptom, not a backlog. For each item, tell the maintainer before starting the work:
- `before-you-plan-or-execute-open-issues-and-pull-requests:5` (lines 3329–3330): - **A person is waiting** (an issue or PR from someone, or a question in one): suggest a reply for the maintainer to send. Never post it yourself.
- `before-you-plan-or-execute-open-issues-and-pull-requests:6` (lines 3331–3332): - **A Renovate PR is not going to clear itself** (a failing required check, a merge conflict, a pins-bot step that cannot run, an update that needs a code change): say why, and suggest what to do about it.
- `before-you-plan-or-execute-open-issues-and-pull-requests:7` (lines 3333–3333): - **Anything else open**: say what it is and whether it bears on the planned work.

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
