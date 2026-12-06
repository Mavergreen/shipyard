# repo-bootstrap-branch

State: implemented for explicit verification of a supplied prospective
before-main observation and committed bootstrap workflow coverage.

A successful paginated branch inventory now supplies the setup command’s evidence for the presence or absence of `main`. An unavailable or inconsistent inventory stops settle before it writes settings.

Fleet's read-only preflight distinguishes the current presence of
`main`, a successfully observed bootstrap branch, and the CI workflows
that actually apply to its push. A workflow excluded by the committed
trigger cannot make that preflight green.

Public dmg-codecs events show `first-push` creation and the
`ci-nudge` push before `main` creation on November 26. The two
original commits share the same three workflow blobs. The native
trigger reader excludes both early branches from all three push
workflows, and the retained public run list contains no `ci-nudge`
push run. The first retained runs are on `main`. This establishes the
expected lack of an applicable early run from original source and
retained events. The pre-main workflow API response and explicit
first-push approval remain separate evidence.

Run `shipyard-check --fleet-preflight-ready` before adopting lifecycle
preflight locally or in CI. It fingerprints the selected host executable
and checks the preflight interface in isolation. Compare that fingerprint
to the selected release artifact. Repository credentials and provider
observations have their own acceptance steps.

Use Fleet's complete JSON setup preflight on the proposed bootstrap ref:
omit the per-workflow selector so Fleet reads the entire committed inventory.
The native receiver is
`sh scripts/policy/remote.sh bootstrap-report --root PRODUCT --repo OWNER/REPO
--ref refs/heads/BRANCH --revision COMMIT --readback-sha256 SHA256` with the
exact before-main/v1 Fleet JSON on standard input. The receipt binds the clean
local commit and repository, two complete branch reads with the same
bootstrap head and main absent, all exact committed workflows, and a
successful matching run and job set for each applicable push workflow. A
supplied observation must have finished and begun within the previous ten
minutes. Empty or excluded workflow sets cannot establish a successful run.

A receipt describes the supplied observations. Creating or pushing a branch,
maintainer approval and absence of changes after the last provider read
remain separate.

Native verifier: `scripts/policy/bootstrap-report.sh`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.
The historical setup note below predates the exact branch and run evidence review.

### creating-a-family-repo:4 (3761–3765)

Binding: The prospective supplied receipt checks that main is absent and only
counts a run whose committed workflow applies to the bootstrap push. The
historical GitHub workflow listing and maintainer approval are separate.

> 2. Push the history to a branch first and let CI go green there (see "Propose a branch when only CI
>    can prove it"), then push `main`. A workflow whose triggers all name `main` runs on no other
>    branch, and GitHub lists no workflow until one has run: so `actions/workflows` counting 0 and
>    `workflow_dispatch` returning 404 before `main` exists is expected, not a stuck repo (dmg-codecs,
>    2026-11-26). Only a workflow that triggers on the first-push branch can go green there.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
