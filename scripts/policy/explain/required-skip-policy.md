# required-skip-policy

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/same-tree-green.sh`. Tier: workflow.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### smoke-only-in-a-publishing-run:4 (1301–1311)

Binding: Finding: smoke-only-publishing/required-skip-policy: mirror every extra publish if term, skipped smoke passes required only when publish skips; macOS build itself remains PR gate and must not be similarly skipped; retain two revisit triggers.

> (`needs.build.outputs.publish == 'yes'` where `build` still decides; every extra term of publish's `if:`,
> such as recaulk's `&& github.ref == 'refs/heads/main'`, goes on modern-smoke's too.) A skipped modern-smoke passes the
> `required` gate, and publish is skipped by the same term, so nothing ships unsmoked. **Why:** an
> ingredient-PR merge spent two macOS builds, the push run and repackage's dispatch, though only the
> dispatch publishes. **What is lost:** a PR no longer shows its arm64 slice running; the first run that
> does is the release itself, which then fails before publish rather than after merge. **macOS build
> jobs are not gated the same way:** where `build` itself runs on macOS it is the run's only build, and
> a PR's build is the automerge gate's evidence, so skipping it would merge unbuilt changes. A build
> that has moved to Linux needs no gating; check 36 drives the rest there. **Revisit when** GitHub
> changes macOS runner availability or pricing, or a release fails modern-smoke on something a PR run
> would have caught a day earlier.

### skip-a-build-of-a-tree-that-is-already-green:6 (1354–1363)

Binding: Finding: required-skip-policy/same-tree-reuse: exact API job names, include matrix/reusable names; required gate accepts skipped with !cancelled, collect/publish never; empty required-jobs or >100 listings fail safe by building; preserve external-input limitation and revisit hidden failure/build-twice proof.

> `require-jobs` is one exact job name per line; a matrix job is spelled as the jobs API shows it, such as
> `build (x86_64)`, and a reusable-workflow job is named `caller / callee` there. List your build jobs. A gate
> job that `needs:` a skipped build (the family `required` gate) uses `!cancelled()` and treats `skipped` as
> success; a collect or publish job never treats a skipped build as success. **What is lost:** main's caches
> refresh only on building runs. **Limits:** the run and job lists are not paginated past 100, so a huge
> matrix fails safe by building; an empty `require-jobs` never skips; the match cannot see what lives outside
> the tree (a newer runner image, toolchain releases fetched at build time), which is accepted because the run
> does not publish. **Revisit when** a skipped run hides a failure that a full main build would have caught, or
> when codex's #20 (the build-twice proof) lands: then reconsider reusing a branch run's artifacts for the
> publish itself.

### family-conventions-checked-not-just-written-down:50 (3441–3446)

Binding: Finding:  required-gate-complete/required-skip-policy/publish-retry-scoped: needed failure/cancel fails, skipped passes, empty needs exit2; required-checks derives protection; failed publish retry dispatch only main, tag taken, not reconcile.

> It fails when a needed job failed or was cancelled; skipped passes. `needs` is the action's only input,
> and an empty one is a misconfiguration (exit 2). `required-checks.sh [DIR]` prints what a repo's
> protection must require, read from its workflows, and `setup-family-repo.sh settle` uses it. A
> release workflow's `publish` job gets a caller of `retry-release.yml`, which re-dispatches the release,
> gated, when publish lost its tag to another run (`retry-decision.sh` decides: on `main`, not already a
> reconcile run, tag taken):

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
