# branch-checks-real

State: implemented for a supplied Fleet preflight report with matching
abbreviated classic protection and a corroborated PR job.

Pass the JSON from Fleet `preflight --require-configured-check` to
`sh scripts/policy/remote.sh pull-check-report --repo OWNER/NAME --pull-request N --expected-head SHA --expected-base SHA --check-context NAME`.
The report binds the supplied bytes, expected open PR revisions, exact
context and provider App, Actions job, and observed conclusion.
A failed job stays a failure in the receipt. A skipped or unknown
outcome leaves this scoped check blocked. Full classic update policy,
effective administrator enforcement, and settings changes require
separate provider evidence and authority.

Existing or intended home: `fleet:configure`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### renovate-automerge:12 (611–611)

Binding: Finding:  automerge-enabled/branch-checks-real: both repo auto-merge and required PR check necessary for prompt native auto-merge; lead-in to :13/:14.

> - **For a green-gated PR to merge *promptly*, native auto-merge needs BOTH** (either alone is inert):

### renovate-automerge:14 (614–616)

Binding: Finding:  branch-checks-real: require actual PR build check on main, strict false and enforce_admins false for classic protection.

>   2. **branch protection on `main` requiring the PR build check** — GitHub only *arms* auto-merge when a
>      required check is pending. Set `strict:false` (no forced rebases) + `enforce_admins:false`
>      (maintainers keep direct-push):

### renovate-automerge:16 (621–624)

Binding: Finding:  branch-checks-real: required context is exact real check-run job name; discover rather than guess; no required check makes prompt auto-merge inert.

>   The context is the build **job name** (`build`, `build-macos`, or a job's `name:` string) — read the exact string from a real check-run first
>   (`gh api repos/OWNER/REPO/commits/main/check-runs --jq '[.check_runs[].name]|unique'`); a typo requires a
>   check that never reports and **blocks every merge**. Without the required check, `allow_auto_merge` is
>   inert and the PR merges only on Renovate's next scan (still gated, just not instant).

### renovate-automerge:19 (637–642)

Binding: Finding:  branch-checks-real: choose a real check-run that runs on PR, not push-only build; shipyard example required (ci), discover exact name.

> **Read the required context from a real check-run, never by analogy.** The context is the build job
> name, and the right one is a job that runs *on pull requests*. shipyard's own release job is named
> `build` but its workflow is push-only, so requiring `build` there would have blocked every PR
> forever. Its PR-visible check is `ci.yml`'s gate job, `required (ci)`, which needs `linux` and
> `package` (`sh scripts/required-checks.sh` prints it). Check first:
> `gh api repos/OWNER/REPO/commits/main/check-runs --jq '[.check_runs[].name]|unique'`

### acceptance-on-real-10-9:12 (2546–2551)

Binding: Finding:  target-required/branch-checks-real: required main check names actual job or local caller/callee, settle requires PR gates and conventions; required aggregate gate fails on VM failure even if skipped check itself passes.

> **Required on main.** The job is a required status check on main. `setup-family-repo.sh settle`
> requires the repo's `required (<stem>)` gates and its conventions job (when a caller exists), and
> `audit-repo-settings.sh` flags a main whose required checks lack the job's check name (its `name:` if
> set, else its job id; `<caller> / <called job>` for a local reusable workflow). A required check
> that is SKIPPED passes on GitHub. That is harmless here: the `required` gate fails when a job it
> needs fails, so the VM job's failure fails the PR.

### new-project-checklist:2 (3813–3816)

Binding: Finding:  renovate-path/renovate-shared-preset/pr-build-required/automerge-enabled/branch-checks-real: canonical config extends preset and upstream manager, PR check or true if no build; prompt automerge needs both repo setting and real required check. Preserve later policy exception to narrow patch/minor rules.

> 1. `.github/renovate.json` (that path; see "Renovate & automerge"): extend shipyard; add the upstream `customManager` + patch/minor rules; ensure a
>    PR check exists (or set `ignoreTests: true` if no build). For *prompt* automerge, enable **Allow
>    auto-merge** AND add **branch protection requiring the build check** — both are needed, and
>    `setup-family-repo.sh settle` writes both (see "Creating a family repo").

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
