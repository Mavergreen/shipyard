# branch-before-ci-only

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/lifecycle-preflight.sh`. Tier: decision.

For a proposed linear update to main, lifecycle preflight records each changed
workflow path and suggests a separate CI ref tied to the proposed commit. A
complete, inactive run sample supports the record. An unresolved sample or
source history blocks it. The record contains no approval and observes no CI
outcome for the suggested branch.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### pushing-is-a-request-for-ci-feedback-not-a-save-button:7 (994–994)

Binding: Finding:  branch-before-ci-only: propose branch when only GitHub CI can prove change; examples follow.

> - **Propose a branch when only GitHub CI can prove the change.** Examples:

### pushing-is-a-request-for-ci-feedback-not-a-save-button:8 (995–995)

Binding: Finding:  branch-before-ci-only: workflow changes are CI-only branch example, contextual to :7.

>   - a `release.yml` or other workflow change;

### pushing-is-a-request-for-ci-feedback-not-a-save-button:9 (996–996)

Binding: Finding:  branch-before-ci-only: new job is CI-only branch example.

>   - a new job;

### pushing-is-a-request-for-ci-feedback-not-a-save-button:10 (997–997)

Binding: Finding:  branch-before-ci-only: opposite host job when unavailable locally is CI-only branch example.

>   - a job for the other kind of host (macOS-only work from a Linux box, or the reverse);

### pushing-is-a-request-for-ci-feedback-not-a-save-button:11 (998–998)

Binding: Finding:  branch-before-ci-only: first real run being release is CI-only branch example.

>   - anything whose first real run is a release.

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
