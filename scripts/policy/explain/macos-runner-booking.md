# macos-runner-booking

State: implemented for the booking request on a bound push with a closed
tracked workflow graph and fixed runner labels.

Contract: Before any push/dispatch/rerun that starts macos-* jobs, record repo, commit, jobs and expected minutes and obtain coordinator go-now/go-after approval. Book automatic ingredient-merge releases with the merge. Linux and 10.9 guests on Linux are exempt. Report hosted-capacity cancellation and do not independently redispatch; revisit with owned Mac capacity or stable hosted availability.

For a bound GitHub push proposal, `lifecycle-preflight.sh --macos-booking FILE`
reports the repository, revision, potentially scheduled hosted macOS jobs,
their fixed runner labels and the supplied minutes. It applies the current
tracked triggers to the proposed ref and changed paths, then follows closed
local reusable workflow calls. Unresolved calls, runner labels or matrices
block the request. The report includes conditional jobs that may run, and
omits jobs explicitly disabled by a literal false condition.

The estimates file uses schema `shipyard-macos-booking-minutes/v1`. Each
four-field `job` row contains a workflow and instance-qualified job such as
`.github/workflows/ci.yml#root/reusable/smoke`, its runner label, and a
positive integer number of minutes. The `end` row carries the job count.
A fully verified request remains blocked for coordinator approval. The
report can show that booking is inapplicable when no hosted macOS job is
possible in the supported source graph. Capacity, actual scheduling,
dispatches, reruns and the coordinator's decision require separate evidence.

Runner: `scripts/policy/workflow/macos-booking.sh` via
`scripts/lifecycle-preflight.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:7 (1132–1139)

Binding: Book coordinator capacity before Mac-triggering push/dispatch/rerun with repo/commit/jobs/minutes, including automatic ingredient releases; await explicit go-now/go-after. Linux/guest-on-Linux exempt; report capacity cancellation rather than self-redispatch; preserve revisit triggers.

> **Book macOS runner time with the shipyard session first.** A session asks the shipyard session (the
> family's coordinator) before anything that starts a `macos-*` job: a push to a branch or to `main` whose
> workflows run one, a workflow dispatch, or a re-run. It names the repo, the commit, the jobs and their
> expected minutes, and waits for "go now" or "go after X". A release that a merged ingredient bump starts on
> its own is booked along with that merge. Linux jobs, and 10.9 guest jobs on Linux runners, need no booking.
> GitHub's hosted macOS capacity runs out on busy days; when it cancels a job for capacity, the session
> reports to the shipyard session and does not re-dispatch on its own. **Revisit when** the family has its
> own macOS runners, or GitHub's hosted capacity stops running out.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
