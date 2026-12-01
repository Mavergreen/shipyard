# tests-discovered

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

Source obligations (frozen skill at 49620af0):

- `family-conventions-checked-not-just-written-down:8` (lines 3361–3361): | **2.** Test files exist ⇒ some workflow runs them, on a non-comment line | Nine unrun tests, two silently rotted, is what "we'll wire it up later" looks like — a commented-out `run-repo-tests.sh` line must not read as wired |
- `running-a-repo-s-tests:1` (lines 3631–3631): ## Running a repo's tests
- `running-a-repo-s-tests:2` (lines 3633–3636): - **Use the shared runner: `sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh" [ctest-preset]`.** It runs every top-level `tests/*.sh` and `tests/*.bats` — or `ctest` where that is the driver — so a newly added test file runs the day it lands. Subdir
- `running-a-repo-s-tests:3` (lines 3637–3641): - **The runner runs test files in parallel, one per CPU, and prints results in file order.** A test file gets stdin from `/dev/null` and runs in its own process group. Parallelism needs `perl` (every macOS and Ubuntu runner has it); without
- `running-a-repo-s-tests:4` (lines 3642–3646): - **A test that cannot run yet exits 77 to SKIP**, the same idiom as ctest's `SKIP_RETURN_CODE 77`. Guard on the artifact you need (`[ -d "$OUT" ] || { echo "not built — skipping"; exit 77; }`) rather than failing a CI run that was never go
- `running-a-repo-s-tests:5` (lines 3647–3653): - **A test declares where it can run** (check 22's header line). One declared `# platform: macOS-only -- <why>` is not run off macOS: the runner prints `SKIP <file> (macOS-only)` instead. `run-repo-tests.sh --strict-host` is for a job whose
- `running-a-repo-s-tests:6` (lines 3654–3657): - **`bats` is required, not optional.** `install@v1` installs it on any runner that lacks it, so a `.bats` file with no bats means a broken environment — `run-repo-tests.sh` reports **FAIL**, not SKIP. A skipped assertion is one nobody is c
- `running-a-repo-s-tests:7` (lines 3658–3662): - **An assertion must be able to fail — on 10.9 too.** On bash < 4.1 (10.9's `/bin/bash`, which pkgsrc's bats runs under) a failing `[[ ]]` that is not a test's last command does not fail the test, and on any bash a bare `! cmd` never trips
- `running-a-repo-s-tests:8` (lines 3663–3682): - **A subshell's failure must be read, or 10.9 ignores it.** 10.9's `/bin/sh` is Apple's bash 3.2.53. Under `-e` it does not stop when a `( … )` subshell or a `(( ))` command fails and nothing reads its status, and no ERR trap fires: at the
- `running-a-repo-s-tests:9` (lines 3683–3689): - **A crash is not a pass, even when it exits 0.** On 10.9, whose `sh` is bash 3.2, a script under `set -eu` that dies on an unset variable (or a null `${x:?}`, or a bad substitution) exits **0** if an EXIT trap then succeeds, as every test
- `running-a-repo-s-tests:10` (lines 3690–3693): - **Never hand-enumerate test files in CI.** That is how `macports-legacy-support` ended up with nine test files it had not run since each was written — two of which had rotted: one asserting Renovate's pre-migration `fileMatch` key, one ch

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
