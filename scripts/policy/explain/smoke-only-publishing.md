# smoke-only-publishing

State: implemented for source-bound workflow graph scenarios. Tier: workflow.

The `publish-eligible` graph scope evaluates reviewed modern-smoke operations
against the same trigger and successful version decision as publishing. It
requires a healthy authorized release to reach the smoke and publishing
operations. Each selected publisher depends on successful modern smoke when
that role is declared. The tested feedback, idle main and idle dispatch cases
require smoke to stay skipped.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### arm64-is-built-on-linux:4 (1283–1286)

Binding: Finding: arm64-pure-go-proof/arm64-proof/smoke-only-publishing: pure Go static Linux proof, others late macOS arm64 smoke only on publishing; macos-blocker for Mac builds.

> **Where it is smoked.** Pure-Go arm64 is proven statically, with no macOS ("Pure-Go arm64 slices are
> proven on Linux"). Every other arm64 slice keeps one late `modern-smoke` on a macOS arm64 runner, which
> check 39 gates to publishing runs only. Check 36 keeps pushing build jobs to Linux: an arm64 build on
> macOS needs a named blocker.

### smoke-only-in-a-publishing-run:2 (1299–1303)

Binding: Finding: smoke-only-publishing: smoke only when shared publish decision true, including dispatch/reconcile/releasing main; never nonrelease PR/branch; same publish condition.

> **`modern-smoke` runs only when the run will publish** (check 39): a release dispatch, a
> repackage-on-ingredient-bump dispatch, a reconcile run, or a push to `main` that `version.sh` says
> releases. Pushes that do not release, PRs and branch runs skip it. "Will publish" is decided once, in
> the `ver` step, and read as an output; modern-smoke's `if:` repeats the publish job's term, never a
> condition of its own:

### smoke-only-in-a-publishing-run:3 (1305–1314)

Binding: Finding: EXAMPLE YAML canonical smoke-only-in-a-publishing-run:2; shared publish term and publish needs smoke, acceptance and scan; names/runner are illustrative.

> ```yaml
>   modern-smoke:
>     needs: [ver, build]
>     if: needs.ver.outputs.publish == 'yes'
>     runs-on: macos-26
>   publish:
>     needs: [ver, build, modern-smoke, <10.9 acceptance>, scan]
>     if: needs.ver.outputs.publish == 'yes'
>     uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
> ```

### smoke-only-in-a-publishing-run:4 (1316–1326)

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

### family-conventions-checked-not-just-written-down:41 (3426–3426)

Binding: Finding:  smoke-only-publishing: check39 smoke if includes all top-level publish if terms ignoring status functions/wrappers; missing publish condition fails; separate smoke-gate grandfather.

> | **39.** Where `release.yml` has a `modern-smoke` job, its `if:` carries, as top-level `&&` terms, every term of the publish job's `if:` (the job calling `publish-release.yml`, else `publish`), status functions (`always()`, `success()`, `failure()`, `cancelled()`) aside and `${{ }}` and outer parentheses ignored; a publish job with no `if:` fails with its own message. Grandfathered per repo as `smoke-gate <repo> release.yml:modern-smoke`, separately from check 37's `modern-smoke` line | modern-smoke proves the arm64 slice of what will SHIP; a push, a PR or a branch run ships nothing, so a smoke there is a macOS runner spent on evidence nobody uses. An ingredient-PR merge used to spend two: the push run and repackage's dispatch. Sharing the publish job's own term, an output of the job that decides, keeps one decision instead of two copies that drift. See "Smoke only in a publishing run", above |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
