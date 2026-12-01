# automerge-preset-no-repeat

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `fleet:configure`. Tier: remote.

Source obligations (frozen skill at 49620af0):

- `renovate-automerge:7` (lines 590–591): **The `ignoreTests` policy (load-bearing):** the preset now defaults **`ignoreTests: false`** — automerge waits for a green build. That only works if **your repo produces a CI status check on Renovate PRs**:
- `renovate-automerge:8` (lines 593–594): - Give `release.yml` a `pull_request: branches: [main]` trigger (or `push: branches: ['**']`) so the build runs on the bump PR. This is what Renovate's automerge waits on.
- `renovate-automerge:9` (lines 595–599): - **A green PR means merging it publishes** (2026-11-22). Every job the publish job depends on runs on the `pull_request` run too, macOS jobs such as `modern-smoke` included. Automerge waits only on the PR run, so a job skipped there can me
- `renovate-automerge:10` (lines 600–601): - A repo with **no build to gate** must set `ignoreTests: true` locally (opt back into blind automerge) — this is the one legitimate use; shipyard itself does it.
- `renovate-automerge:11` (lines 602–604): - **Do not restate `ignoreTests: false` locally** — the preset sets it, and a local copy silently stops tracking the preset the day the preset changes. `check-family-conventions.sh` fails on it. Overriding with a *different* value (`true`, 
- `renovate-automerge:12` (lines 605–605): - **For a green-gated PR to merge *promptly*, native auto-merge needs BOTH** (either alone is inert):
- `renovate-automerge:13` (lines 606–607): 1. the repo's **"Allow auto-merge"** enabled — off by GitHub default: `gh api -X PATCH repos/OWNER/REPO -f allow_auto_merge=true`; and
- `renovate-automerge:14` (lines 608–610): 2. **branch protection on `main` requiring the PR build check** — GitHub only *arms* auto-merge when a required check is pending. Set `strict:false` (no forced rebases) + `enforce_admins:false` (maintainers keep direct-push):
- `renovate-automerge:15` (lines 611–614): ```sh printf '{"required_status_checks":{"strict":false,"contexts":["build"]},"enforce_admins":false,"required_pull_request_reviews":null,"restrictions":null}' \ | gh api -X PUT repos/OWNER/REPO/branches/main/protection --input - ```
- `renovate-automerge:16` (lines 615–618): The context is the build **job name** (`build`, `build-macos`, or a job's `name:` string) — read the exact string from a real check-run first (`gh api repos/OWNER/REPO/commits/main/check-runs --jq '[.check_runs[].name]|unique'`); a typo req
- `family-conventions-checked-not-just-written-down:10` (lines 3363–3363): | **4.** No Renovate key the shared preset already sets | A local copy silently stops tracking the preset when the preset changes |

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
