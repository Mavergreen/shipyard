# shipyard-maintainer-host-tests

The Linux release workflow records the on-box obligations. The verification
command accepts two complete host reports bound to the published revision and its
test plan. Until both boxes have reported, the release summary lists the test
work to complete.

Contract: Shipyard releases run the Linux gate without macOS/VM CI jobs. After a release changing installer, updater or the 10.9 path, execute the existing maintainer test lists on each required box.

Intended home: `scripts/maintainer-tests.sh`.

The source gate `scripts/policy/workflow/shipyard-linux-jobs.sh` reads
tracked workflow and composite-action models, requires literal Linux
runner labels, and rejects a declared Mavericks VM or shell. Unknown
reusable workflows block the gate until their host is established.
Shipyard's post-publish Linux job records the required suites in the run
summary against the newest earlier release on the same history.

`sh scripts/maintainer-tests.sh --list BOX` resolves the same files that
the on-box runner selects. `--require-passed BOX` requires every listed
test to finish successfully. `scripts/policy/maintainer-test-plan.sh`
compares two exact release commits and lists the required suites on both
boxes from the newer commit. It returns 1 when those suites need to run,
0 when no on-box inputs changed, and 2 when the revision or catalog cannot
be verified. On each selected Mac, `scripts/policy/maintainer-test-capture.sh`
checks the exact release checkout and boot-volume Installer receipt before
and after running that box's full strict suite. Capture records the plan,
receipt and run-output digests. `scripts/policy/maintainer-test-verify.sh`
recomputes the plan from the local release tag and checks both reports for
the exact source, host and complete suite set. A report documents what the
capture observed on that machine. Verification does not query either host.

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
