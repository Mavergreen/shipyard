# smoke-only-publishing

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/policy/workflow/model.sh`. Tier: workflow.

Source obligations (frozen skill at 49620af0):

- `smoke-only-in-a-publishing-run:1` (lines 1282–1282): ### Smoke only in a publishing run
- `smoke-only-in-a-publishing-run:2` (lines 1284–1288): **`modern-smoke` runs only when the run will publish** (check 39): a release dispatch, a repackage-on-ingredient-bump dispatch, a reconcile run, or a push to `main` that `version.sh` says releases. Pushes that do not release, PRs and branch
- `smoke-only-in-a-publishing-run:3` (lines 1290–1299): ```yaml modern-smoke: needs: [ver, build] if: needs.ver.outputs.publish == 'yes' runs-on: macos-26 publish: needs: [ver, build, modern-smoke, <10.9 acceptance>, scan] if: needs.ver.outputs.publish == 'yes' uses: Mavergreen/shipyard/.github/
- `smoke-only-in-a-publishing-run:4` (lines 1301–1311): (`needs.build.outputs.publish == 'yes'` where `build` still decides; every extra term of publish's `if:`, such as recaulk's `&& github.ref == 'refs/heads/main'`, goes on modern-smoke's too.) A skipped modern-smoke passes the `required` gate
- `family-conventions-checked-not-just-written-down:41` (lines 3394–3394): | **39.** Where `release.yml` has a `modern-smoke` job, its `if:` carries, as top-level `&&` terms, every term of the publish job's `if:` (the job calling `publish-release.yml`, else `publish`), status functions (`always()`, `success()`, `f

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
