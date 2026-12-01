# version-linux-gate

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/policy/workflow/model.sh`. Tier: workflow.

Source obligations (frozen skill at 49620af0):

- `linux-gate-first:1` (lines 1126–1126): ### Linux gate first
- `linux-gate-first:2` (lines 1128–1134): **Every macOS job has a Linux job in its `needs:`** (check 38), directly or through another job. That Linux gate runs everything host-agnostic that can fail cheaply, before any macOS runner starts: the run's version and publish decision, th
- `linux-gate-first:3` (lines 1136–1158): ```yaml ver: runs-on: ubuntu-latest outputs: version: ${{ steps.ver.outputs.full }} publish: ${{ steps.ver.outputs.release }} steps: - uses: actions/checkout@v7 with: { fetch-depth: 0, persist-credentials: false } - uses: Mavergreen/shipyar
- `linux-gate-first:4` (lines 1160–1167): A call to a shipyard reusable workflow counts as a Linux job, so `needs: [conventions]` alone passes the check; it does not run the notes, which is the failure the rule was written for, so a release workflow needs both. The macOS build stil
- `family-conventions-checked-not-just-written-down:44` (lines 3397–3397): | **40c.** `release.yml` has a job named `version-check` on an `ubuntu-*` runner (every matrix entry) with a step running `check-release-version.sh` with `--publishing`; when that job's `release-version.sh` call takes `--mode`, every `check

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
