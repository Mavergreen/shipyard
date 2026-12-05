# shipyard-pin-explicit

State: implemented for the explicit temporary release pin review on a
tracked GitHub workflow in a bound push proposal.

Use `lifecycle-preflight.sh --shipyard-pin-review DIRECTORY` with the usual
push proposal and observations to review one temporary patch pin. This
option checks one named, tracked workflow's direct Shipyard `uses` change
from `@v1` to a published `@v1.0.N`, alongside the rationale and the condition
for restoring `@v1`. The report records the release ID, exact tag commit,
GitHub's own immutability flag and the evidence digests. A tag whose API
ref points directly to the commit is supported.

The evidence directory contains `release.json` and `ref.json` from the
public Shipyard `releases/tags/TAG` and `git/ref/tags/TAG` API endpoints.
Its `intent.tsv` has the `shipyard-consumer-pin-intent/v1` schema, ten
three-field `identity` rows and an `end` row with count 10. Use the proposal's
`base-revision` and `revision`, the observation's Unix `sampled-at`, the
`workflow` path, the `uses` target without its ref, the patch `tag` and its
`commit`, the `reason`, `exit-ref` set to `@v1`, and a concrete `exit`
condition. The observation must be current. The reviewer decides whether
the selected release precedes the regression and whether the reason and
exit condition warrant a temporary exception.

The review operation is read-only. The supplied metadata remains an
observation, and maintainer approval and push authorization are separate.

Runner: `scripts/policy/workflow/consumer-pin-review.sh` via
`scripts/lifecycle-preflight.sh`. Tier: decision.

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

### shipyard-consume-its-facilities-never-hand-roll-them:20 (210–213)

Binding: Prefer moving @v1; an immutable released version is a justified exception when standing still is needed.

> **Pinning shipyard: `@v1` normally, `@vX.Y.Z` when you need to stand still.** `@v1` is a *moving*
> tag — it advances on every push to shipyard's `main` and reaches every consumer within minutes, which
> is what makes a shared fix propagate for free. The cost is that a bad shipyard reaches everyone just as
> fast: on 2026-09-09 a defect in conventions check 7d reddened two repos within the hour.

### shipyard-consume-its-facilities-never-hand-roll-them:21 (215–221)

Binding: On breakage choose a real prior immutable release, document why and how the pin exits back to @v1; look up the current patch rather than copying a stale literal.

> Since shipyard cuts `v1.0.N` on every push (`scripts/release-version.sh`, scheme `counter`), every one of those
> pushes is a real, downloadable, pinnable release. So when `@v1` breaks you and you cannot wait for a
> fix, pin the previous version — `uses: Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1.0.<N>`,
> where `<N>` is a real patch number from `gh release list -R Mavergreen/shipyard` (pick the release
> before the bad one) — and move back to `@v1` afterwards. Say why in the diff, so the pin has an exit.
> Never copy a specific `<N>` from this doc: the count advances on every push to shipyard's `main`, so
> any literal written here is stale by the time you read it — always look up the current one.

### common-mistakes:11 (3999–3999)

Binding: Use installed @v1 normally rather than vendoring shipyard or SHA-pinning the action.

> - Vendoring shipyard or pinning its action to a SHA → consume `@v1` via the install action.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
