# required-gate-complete

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/required-gate.sh`. Tier: workflow.

Source obligations (frozen skill at 49620af0):

- `family-conventions-checked-not-just-written-down:48` (lines 3426–3428): **The required gate (checks 30-34, not landed yet; adopted per repo).** Branch protection requires one check per PR-triggered workflow, `required (<stem>)`, so a job added later is covered without touching the protection. Each such workflow
- `family-conventions-checked-not-just-written-down:49` (lines 3430–3439): ```yaml required: name: required (<stem>) if: always() needs: [every other job] runs-on: ubuntu-latest steps: - uses: Mavergreen/shipyard/.github/actions/required-gate@v1 with: { needs: "${{ toJSON(needs) }}" } ```
- `family-conventions-checked-not-just-written-down:50` (lines 3441–3446): It fails when a needed job failed or was cancelled; skipped passes. `needs` is the action's only input, and an empty one is a misconfiguration (exit 2). `required-checks.sh [DIR]` prints what a repo's protection must require, read from its 
- `family-conventions-checked-not-just-written-down:51` (lines 3448–3455): ```yaml retry: needs: [publish] if: always() && needs.publish.result == 'failure' permissions: { contents: read, actions: write } uses: Mavergreen/shipyard/.github/workflows/retry-release.yml@v1 with: { version: <the same expression publish

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
