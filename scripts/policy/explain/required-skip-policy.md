# required-skip-policy

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/same-tree-green.sh`. Tier: workflow.

Source obligations (frozen skill at 49620af0):

- `skip-a-build-of-a-tree-that-is-already-green:1` (lines 1313–1313): ### Skip a build of a tree that is already green
- `skip-a-build-of-a-tree-that-is-already-green:2` (lines 1315–1319): **A run that will not publish skips its build jobs when an earlier run of the same tree is already green; a publishing run always builds.** The `same-tree` action, called in the `version` job after `install@v1`, stamps the run `same-tree.<t
- `skip-a-build-of-a-tree-that-is-already-green:3` (lines 1321–1340): ```yaml version: permissions: { contents: read, actions: read } outputs: reuse: ${{ steps.same-tree.outputs.reuse }} steps: - uses: actions/checkout@v7 - uses: Mavergreen/shipyard/.github/actions/install@v1 # ... the step with id: ver that 
- `skip-a-build-of-a-tree-that-is-already-green:4` (lines 1342–1347): The `same-tree` step runs after `actions/checkout` (the tree must be checked out, full history is not needed; without a checkout the stamp is empty and nothing ever skips) and after the step that sets the publish decision. It takes that ste
- `skip-a-build-of-a-tree-that-is-already-green:5` (lines 1349–1352): **Forcing a build:** any `publish` value other than exactly `false` or `no` builds, so pass a forcing value in front of the real one: `publish: ${{ (github.event_name == 'schedule' || inputs.full-build) && 'build' || steps.ver.outputs.publi
- `skip-a-build-of-a-tree-that-is-already-green:6` (lines 1354–1363): `require-jobs` is one exact job name per line; a matrix job is spelled as the jobs API shows it, such as `build (x86_64)`, and a reusable-workflow job is named `caller / callee` there. List your build jobs. A gate job that `needs:` a skippe
- `family-conventions-checked-not-just-written-down:48` (lines 3426–3428): **The required gate (checks 30-34, not landed yet; adopted per repo).** Branch protection requires one check per PR-triggered workflow, `required (<stem>)`, so a job added later is covered without touching the protection. Each such workflow
- `family-conventions-checked-not-just-written-down:49` (lines 3430–3439): ```yaml required: name: required (<stem>) if: always() needs: [every other job] runs-on: ubuntu-latest steps: - uses: Mavergreen/shipyard/.github/actions/required-gate@v1 with: { needs: "${{ toJSON(needs) }}" } ```
- `family-conventions-checked-not-just-written-down:50` (lines 3441–3446): It fails when a needed job failed or was cancelled; skipped passes. `needs` is the action's only input, and an empty one is a misconfiguration (exit 2). `required-checks.sh [DIR]` prints what a repo's protection must require, read from its 
- `family-conventions-checked-not-just-written-down:51` (lines 3448–3455): ```yaml retry: needs: [publish] if: always() && needs.publish.result == 'failure' permissions: { contents: read, actions: write } uses: Mavergreen/shipyard/.github/workflows/retry-release.yml@v1 with: { version: <the same expression publish

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
