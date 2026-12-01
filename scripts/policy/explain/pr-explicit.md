# pr-explicit

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/lifecycle-preflight.sh`. Tier: decision.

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
