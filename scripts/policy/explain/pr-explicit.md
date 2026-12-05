# pr-explicit

State: implemented for an exact PR-only required-check request in a
source-bound review of main.

Use `lifecycle-preflight.sh --operation review --pr-review DIRECTORY` with
the ordinary main proposal and observations to prepare a request for a
specific PR-only required check. The report binds the planned head ref, exact
base and proposed source revisions, tracked workflow, canonical required
aggregate and observed GitHub Actions requirement. It follows the current
PR trigger and path filters and rejects ambiguous check names, additional
events on the selected workflow, or a configured merge queue.

The directory contains `checks.json` in Fleet's existing
`github-required-check-metadata/v1` format. The named check must be
configured for the observed repository and main, with a classic check or an
active ruleset that identifies GitHub Actions as the producer. The
`intent.tsv` uses schema `shipyard-pr-approval-intent/v1` and seven
three-field `identity` records for `repository`, `base-revision`, `revision`,
`sampled-at`, `head-ref`, `workflow`, and `reason`, followed by
an `end` row with count 7. Use the same sample time as the bound lifecycle
observation.

A complete request records why this exact PR is proposed and stays blocked
for explicit maintainer agreement. Actual check execution, agreement, and
PR creation remain separate. Other reasons for requesting a PR and
bot or contributor routes remain outside this source check.

Runner: `scripts/policy/workflow/pr-approval-request.sh` via
`scripts/lifecycle-preflight.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### pushing-is-a-request-for-ci-feedback-not-a-save-button:6 (990–993)

Binding: Finding:  pr-explicit: default direct main where authorized; PR needs specific reason stated and maintainer agreement, except bot/Renovate/external PR workflows. Session user instructions prevail.

> - **Push straight to `main` by default.** A PR needs a specific reason (CI's verdict before a change
>   can publish in an auto-cut repo, or a change someone else should see first); state it and ask the
>   maintainer before opening one. Otherwise PRs come from Renovate, bots pushing to its branches, and
>   outside contributors.

### pushing-is-a-request-for-ci-feedback-not-a-save-button:12 (1000–1007)

Binding: Finding:  branch-before-ci-only/history-fast-forward/pr-explicit: explain proposed CI-only branch and obtain maintainer agreement, green then rebase/fast-forward no merge commit; PR only when protection requires PR checks and permission each time. Session instructions prevail.

>   Say so ("only CI can prove this; I propose branch `<name>`") and push there once the maintainer
>   agrees. `main` stays green while CI finds what local runs can't. Once the branch is green, rebase it
>   onto `main` and fast-forward; never a merge commit. Open a PR only when branch protection's
>   required checks run on PRs alone, and ask the maintainer each time. longboat's phase 3 went straight
>   to `main` and stayed red across three fix pushes, on a bash 3.2 parse error, gawk's `-v` escapes and
>   `fsck_hfs` needing a device. None of those showed locally. (Maintainer, 2026-10-14: "this was the
>   kind of work where I expected you to propose working on a branch so that testing the code in GitHub
>   could happen without touching main until we were confident in it.")

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
