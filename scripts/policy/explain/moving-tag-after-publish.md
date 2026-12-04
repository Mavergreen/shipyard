# moving-tag-after-publish

State: implemented for Shipyard’s release workflow and its moving major tag.

Runner: `scripts/policy/workflow/major-tag.sh`. Tier: workflow.

Shipyard’s tag writer waits for successful publication of the exact checked
release. It verifies the immutable tag points to the job's commit, confirms
that the moving tag advances along that history, and uses the observed ref
as a Git push lease. A concurrent advancement causes another observation.
The GitHub token is scoped to the tag writer step.

Run `sh scripts/policy/workflow/major-tag.sh --workflow .github/workflows/release.yml`
to inspect the wiring. `tests/move-major-tag-test.sh` checks the actual workflow,
the lease and ancestry through a disposable local repository.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:16 (182–193)

Binding: Moving @v1 is native Renovate-managed, not SHA/custom manager/marker/manual moves. Counter release publishes before fast-forward, requiring build/key scan/Linux tests; shipyard has no macOS/VM CI and required per-box maintainer release tests.

> - `@v1` is the **moving major tag**; Renovate's native github-actions manager tracks it — **no custom
>   manager, no SHA pin, no marker comment** for it. It moves **automatically**: shipyard's `release.yml`
>   runs on every push to `main`, derives the version with `scripts/release-version.sh` (shipyard declares `counter`:
>   `v1.0.N`, the last tag's N+1), publishes a GitHub Release for the immutable
>   `vX.Y.Z`, and fast-forwards `@v1` to that commit. So a shipyard change reaches consumers by **pushing
>   `main`** — never move `@v1` by hand, and there's no separate "publish" step to run.
>   **The fast-forward happens only AFTER publish succeeds**, and publish needs the build, the key scan
>   and the Linux suites (`linux`): `@v1` must never name a version that failed to release, because
>   fifteen repos would consume it within minutes of the move. shipyard runs no macOS job and no 10.9 VM
>   job: it is unlikely to break on 10.9, and a break is found quickly. Its tests that need a 10.9 box or
>   a modern Mac are listed in `tests/maintainer-tests`, by box, and run by hand: after a release that
>   changes the installer, the updater or the 10.9 path, run `sh scripts/maintainer-tests.sh BOX` on each box.

Run `shipyard-check --list` to discover this workflow contract.
