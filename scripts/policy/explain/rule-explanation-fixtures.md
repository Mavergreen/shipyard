# rule-explanation-fixtures

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

Source obligations (frozen skill at 49620af0):

- `family-conventions-checked-not-just-written-down:88` (lines 3611–3614): **20. A repo that commits `CMakePresets.json` must gitignore `CMakeUserPresets.json`.** That file is the per-developer build-location override, beside an exported `MAVERICKS_BUILD_ROOT`. Left unignored it sits in `git status` and gets commi
- `family-conventions-checked-not-just-written-down:89` (lines 3616–3616): Wire it with the reusable workflow — three lines, and it never changes when a check is added:
- `family-conventions-checked-not-just-written-down:90` (lines 3618–3622): ```yaml jobs: conventions: uses: Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1 ```
- `family-conventions-checked-not-just-written-down:91` (lines 3624–3626): It checks out shipyard itself rather than expecting `$SHIPYARD_SCRIPTS`, so it also gates repos that do not consume shipyard's CMake side at all (swift-toolchain builds and mirrors — no install step, no updater, no `.pkg`). A gate only some
- `family-conventions-checked-not-just-written-down:92` (lines 3628–3629): Adding a check is cheap; adding one **without its rule here** is a trap for the next person. Land both in the same commit.

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
