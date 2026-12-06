# repo-settle-complete

State: implemented for explicit verification of a complete supplied settlement
readback. The setup command also verifies its repository and classic protection
readback. Provider changes require their own authority.

For an observed `main`, the setup command derives the checks from that exact
revision before moving pull requests unless the operator names the checks. It
verifies the protected checks before changing the default branch and after
settings are applied. It also reads back the repository settings, Actions token
permissions, main revision and retention of the old default branch with no
open pull requests remaining there. The result covers the state observed during the run. Current pull-request producer
applicability requires separate provider evidence.

A successful paginated branch inventory now supplies the setup command’s evidence for the presence or absence of `main`. An unavailable or inconsistent inventory stops settle before it writes settings.

Run `sh scripts/setup-family-repo.sh settle NAME [CHECK...]` for an authorized
settings reconciliation. The same script is available under the installed
Shipyard scripts directory. Repeating settlement with the same main and checks
yields the same managed settings and protection. Once main is the default,
settle leaves pull requests on their current base. For the read-only
organization audit, run `shipyard-check --explain remote-audit`.

`setup-family-repo.sh settle-review NAME [CHECK...]` exposes the same setup
preflight as a read-only report. It binds the sampled `main` revision, the
old default branch and open pull requests to be retargeted, the named check
contexts, and the planned repository and Actions settings. It checks those
provider identities again before reporting the plan. Exact pull-request
workflow producer proof and post-mutation readback remain separate. Save the
review and its SHA-256 before changing the default branch, then use that
same review to check the final readback.

A supplied readback can be checked offline with
`sh scripts/policy/remote.sh settle-report --root DIR --repo OWNER/NAME --expected-main SHA --review FILE --review-sha256 SHA`.
It binds the reviewed bootstrap branch and PR list to the exact clean
`main` checkout and readback. Before emitting a pass, the verifier checks
the exported declarations' source snapshot against the original commit tree
and rechecks the local origin. If the commit bytes cannot be verified, it
stops without emitting a receipt. Supply a normalized
`shipyard-settlement-readback/v1` JSON record with the sampling time,
repository and organization IDs, branch revisions, old-base pull
inventory, retargeted pull results, repository and Actions settings,
and full classic protection. If the review observed no pulls to retarget, it
contains `retarget-pulls` set to `-` and the readback has an empty `retargeted_pulls`
array. The reviewed and observed auto-merge values must
also match the independent native declaration. If the source declares the VM package,
include the matching completed Fleet package preview showing Write
access or stronger. If the source declares Pins Bot, include
`app_access` with `execution_authority` set to `none`, the exact
`source_revision` and `source_digest`, and the installation `locator`
and `metadata` verified by the shared App access rule. That metadata
must match the readback's organization and exact reviewed repository.
The fixtures exercise the complete matching case, withheld settings
and mismatched installation evidence. Actual provider
settlement remains pending whenever its authenticated evidence is
unavailable, and the receipt grants no execution authority.

Existing or intended home: `fleet:configure`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### multiple-upstream-lines:13 (967–970)

Binding: The scoped readback checks default main, review-derived settings and
required contexts against the same source. Actual PR workflow producer
coverage requires its own provider observations.

> 5. `sh scripts/setup-family-repo.sh settle <product>-<line>` once `main` has its workflows: auto-merge,
>    branch protection requiring each PR workflow's `required (<stem>)` gate, plus the conventions
>    job where a caller exists (read from `main`'s tracked workflow files), and the rest of the family's
>    settings.

### creating-a-family-repo:5 (3766–3773)

Binding: The supplied verifier covers exact main, retargeted pulls, retained
bootstrap, named checks and expected settings. Provider settlement and branch
deletion remain separate operations.

> 3. `sh scripts/setup-family-repo.sh settle NAME` again: with `main` there, it moves the open PRs based
>    on the first-push branch to `main`, makes `main` the default branch and protects it, requiring what
>    `scripts/required-checks.sh` prints for `main`'s workflow files: each PR workflow's
>    `required (<stem>)` and the conventions job, where a caller exists (name the checks instead to
>    choose; a PR workflow with no such gate makes settle fail). Without that protection auto-merge is
>    inert (see Renovate, above).
>    Delete the first-push branch only after this: deleting a PR's base closes the PR, and Renovate
>    reads that as a rejection and ignores the update (python-315 and make, 2026-10-18).

### creating-a-family-repo:8 (3780–3781)

Binding: Finding:  repo-settle-complete/remote-audit: settle idempotent on existing repo, audit settings detects drift.

> `settle` is idempotent, so it also brings an existing repo back in line;
> `sh scripts/audit-repo-settings.sh` lists every repo that has drifted.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
