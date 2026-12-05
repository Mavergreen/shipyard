# target-required

State: implemented for the release workflow dependency of a package producer.

Checkout policy discovers authored package production and verifies that each
publisher directly needs a mandatory job using Mavericks VM. A release-local
reusable guest workflow can satisfy the gate. A publisher that overrides
dependency success, a VM step that tolerates failure, an uncalled workflow
and a remote reusable workflow cannot satisfy the dependency. Scoped coverage
gaps leave the guest gate required; a complete recorded exemption can waive it.

The runtime checks measure the installed package and required test results.
The repository settings audit checks which GitHub contexts are required on main.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### acceptance-on-real-10-9:2 (2509–2511)

Binding: Finding:  target-required: every pkg installs/runs on real 10.9 before publish; check29 verifies job and publish dependency, not its coverage.

> **Every product that ships a `.pkg` is installed and run on real 10.9 before it publishes.** Check 29
> (see the family-conventions checks table, further below) enforces that the job exists and that publish
> waits for it; what the job covers is the convention below, not a check.

### acceptance-on-real-10-9:3 (2513–2522)

Binding: Finding:  target-required: release.yml own job or called local reusable invokes VM and installs own pkg without CLT, publish directly needs it; uncalled/remote workflows do not count, publishing-only job valid.

> **The job.** A job in `.github/workflows/release.yml` whose steps run `uses: Mavergreen/mavericks-vm@v1`
> (any job name today: `vm-test`, `on-mavericks`, `e2e`; the flag day renames them all `on-target`). It
> installs the run's OWN pkg(s) in the 10.9 guest, which has no Command Line Tools, and exercises them.
> The publish job (the one calling `publish-release.yml`) lists it in `needs:` directly. Publish can
> only need jobs in its own workflow, so the job is in `release.yml`: either the `uses:` is among its
> own steps, or it calls a LOCAL reusable workflow (`uses: ./.github/workflows/<file>.yml`, claude-code's
> `on-mavericks`) whose own steps run it. A job elsewhere that release.yml does not call does not count,
> and neither does a remote reusable workflow (`owner/repo/…@ref`), which check 29 cannot read. A job
> that runs only on publishing runs (`if:` publish, as container-tools' `on-mavericks` does) still
> satisfies it, since publish needs it.

### acceptance-on-real-10-9:10 (2535–2536)

Binding: Finding:  target-required/target-no-skip: openssh example downloads own artifact, installs, runs guest smoke failing 77, publish needs guest. Canonical acceptance-on-real-10-9:3–:8, example only.

> openssh's `on-mavericks` is the model: download the dist artifact, install the pkg, run
> `tests/smoke-mavericks.sh` in the guest, fail on 77, and publish needs it.

### acceptance-on-real-10-9:12 (2546–2551)

Binding: Finding:  target-required/branch-checks-real: required main check names actual job or local caller/callee, settle requires PR gates and conventions; required aggregate gate fails on VM failure even if skipped check itself passes.

> **Required on main.** The job is a required status check on main. `setup-family-repo.sh settle`
> requires the repo's `required (<stem>)` gates and its conventions job (when a caller exists), and
> `audit-repo-settings.sh` flags a main whose required checks lack the job's check name (its `name:` if
> set, else its job id; `<caller> / <called job>` for a local reusable workflow). A required check
> that is SKIPPED passes on GitHub. That is harmless here: the `required` gate fails when a job it
> needs fails, so the VM job's failure fails the PR.

### acceptance-on-real-10-9:16 (2567–2568)

Binding: Finding:  target-required: revisit when standardized on-target job names permit direct check rather than inference.

> **Revisit** when the flag day renames the jobs to `on-target`: check 29 can then ask for the name, and
> the audit can stop inferring the check name from the job.

### family-conventions-checked-not-just-written-down:36 (3421–3421)

Binding: Finding:  target-required/target-gap-scoped: check29 release-local VM job and publish needs it, bare on-target exception only; scoped part records gap and no globs.

> | **29.** A repo that builds a `.pkg` (the same test as 21) has a job in `release.yml` whose steps use `Mavergreen/mavericks-vm@`, or that calls a local reusable workflow (`./.github/workflows/<file>.yml`) whose steps do (comments do not count; an uncalled job in another workflow file and a remote reusable workflow do not count), and the job calling `publish-release.yml` (else the job named `publish`) lists one such job in `needs:`, as a list or a scalar; or `INGREDIENTS.md` declares a bare `- on-target: <reason>`. A scoped `- on-target:<part>: <reason>` declares a coverage gap and exempts nothing; a glob for `<part>` is refused | A pkg nobody installed on 10.9 is the one failure every modern-host gate misses by construction: the runner that would catch a missing symbol, a postinstall that assumes a newer tool or a stale install is never 10.9. Two failures: no such job, and a publish that does not need it, since a job publish does not wait for is a report, not a gate. See "Acceptance on real 10.9", above |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
