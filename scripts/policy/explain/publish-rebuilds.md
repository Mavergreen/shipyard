# publish-rebuilds

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/same-tree-green.sh`. Tier: workflow.

Source obligations (frozen skill at 49620af0):

- `skip-a-build-of-a-tree-that-is-already-green:1` (lines 1313–1313): ### Skip a build of a tree that is already green
- `skip-a-build-of-a-tree-that-is-already-green:2` (lines 1315–1319): **A run that will not publish skips its build jobs when an earlier run of the same tree is already green; a publishing run always builds.** The `same-tree` action, called in the `version` job after `install@v1`, stamps the run `same-tree.<t
- `skip-a-build-of-a-tree-that-is-already-green:3` (lines 1321–1340): ```yaml version: permissions: { contents: read, actions: read } outputs: reuse: ${{ steps.same-tree.outputs.reuse }} steps: - uses: actions/checkout@v7 - uses: Mavergreen/shipyard/.github/actions/install@v1 # ... the step with id: ver that 
- `skip-a-build-of-a-tree-that-is-already-green:4` (lines 1342–1347): The `same-tree` step runs after `actions/checkout` (the tree must be checked out, full history is not needed; without a checkout the stamp is empty and nothing ever skips) and after the step that sets the publish decision. It takes that ste
- `skip-a-build-of-a-tree-that-is-already-green:5` (lines 1349–1352): **Forcing a build:** any `publish` value other than exactly `false` or `no` builds, so pass a forcing value in front of the real one: `publish: ${{ (github.event_name == 'schedule' || inputs.full-build) && 'build' || steps.ver.outputs.publi
- `skip-a-build-of-a-tree-that-is-already-green:6` (lines 1354–1363): `require-jobs` is one exact job name per line; a matrix job is spelled as the jobs API shows it, such as `build (x86_64)`, and a reusable-workflow job is named `caller / callee` there. List your build jobs. A gate job that `needs:` a skippe

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
