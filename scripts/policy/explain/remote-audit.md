# remote-audit

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `fleet:configure`. Tier: remote.

Source obligations (frozen skill at 49620af0):

- `renovate-automerge:17` (lines 620–625): **These two settings are the only conventions the gate cannot check — audit them.** `check-family-conventions.sh` reads a checkout, so every rule it enforces is file-shaped. "Allow auto-merge" and branch protection are GitHub repo state, re
- `renovate-automerge:18` (lines 627–629): Run `sh scripts/audit-repo-settings.sh` (needs `gh`, and admin — reading branch protection is admin-only, which is why this is not a CI gate). It prints both settings for every product repo and exits non-zero when a green bump could not mer
- `renovate-automerge:19` (lines 631–636): **Read the required context from a real check-run, never by analogy.** The context is the build job name, and the right one is a job that runs *on pull requests*. shipyard's own release job is named `build` but its workflow is push-only, so

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
