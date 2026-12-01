# target-required

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/test-evidence.sh`. Tier: runtime.

Source obligations (frozen skill at 49620af0):

- `acceptance-on-real-10-9:1` (lines 2491–2491): ## Acceptance on real 10.9
- `acceptance-on-real-10-9:2` (lines 2493–2495): **Every product that ships a `.pkg` is installed and run on real 10.9 before it publishes.** Check 29 (see the family-conventions checks table, further below) enforces that the job exists and that publish waits for it; what the job covers i
- `acceptance-on-real-10-9:3` (lines 2497–2506): **The job.** A job in `.github/workflows/release.yml` whose steps run `uses: Mavergreen/mavericks-vm@v1` (any job name today: `vm-test`, `on-mavericks`, `e2e`; the flag day renames them all `on-target`). It installs the run's OWN pkg(s) in 
- `acceptance-on-real-10-9:4` (lines 2508–2508): **What the job covers, at least:**
- `acceptance-on-real-10-9:5` (lines 2510–2510): - the run's own pkg installs with `sudo installer -pkg … -target /`, its postinstall included;
- `acceptance-on-real-10-9:6` (lines 2511–2511): - every executable the pkg ships runs, at least `--version` or an equivalent;
- `acceptance-on-real-10-9:7` (lines 2512–2513): - the smoke is keyed to the version the job installed: it asserts the installed manifest's version equals it, so a 10.9 box with an older install fails for the right reason;
- `acceptance-on-real-10-9:8` (lines 2514–2514): - the job's own smoke and guest tests fail on 77; `run-repo-tests.sh` keeps treating 77 as a skip;
- `acceptance-on-real-10-9:9` (lines 2515–2517): - the repo's own tests run, where it has any: `cp -R "$SHIPYARD_SCRIPTS" .shipyard-scripts` on the runner, then `SHIPYARD_SCRIPTS=$PWD/.shipyard-scripts sh .shipyard-scripts/run-repo-tests.sh` in the guest.
- `acceptance-on-real-10-9:10` (lines 2519–2520): openssh's `on-mavericks` is the model: download the dist artifact, install the pkg, run `tests/smoke-mavericks.sh` in the guest, fail on 77, and publish needs it.
- `acceptance-on-real-10-9:11` (lines 2522–2528): **Known traps on stock 10.9:** there is no `python3`; `git` is a CLT stub, so no `git ls-files`; and a test that needs arguments only ctest passes must exit 77 without them, not 1, since `run-repo-tests.sh` runs every `tests/*.sh` bare. The
- `acceptance-on-real-10-9:12` (lines 2530–2535): **Required on main.** The job is a required status check on main. `setup-family-repo.sh settle` requires the repo's `required (<stem>)` gates and its conventions job (when a caller exists), and `audit-repo-settings.sh` flags a main whose re
- `acceptance-on-real-10-9:13` (lines 2537–2537): **Declared, never silently skipped.** Under `INGREDIENTS.md`'s `## Conformance deviations`:
- `acceptance-on-real-10-9:14` (lines 2539–2545): - `- on-target: <reason>` (bare) stands in for the job, and is the only thing that exempts a repo from check 29. Legitimate where the guest cannot be the target: real hardware (magic-trackpad2's kext drives a physical trackpad), a library p
- `acceptance-on-real-10-9:15` (lines 2546–2549): - `- on-target:<part>: <reason>` declares one gap in the job's coverage. `<part>` is one word, with no space, colon or glob character, naming what stays untested in the guest; `deviations.sh` refuses a glob (`- on-target:*: …`) loudly rathe
- `acceptance-on-real-10-9:16` (lines 2551–2552): **Revisit** when the flag day renames the jobs to `on-target`: check 29 can then ask for the name, and the audit can stop inferring the check name from the job.
- `family-conventions-checked-not-just-written-down:36` (lines 3389–3389): | **29.** A repo that builds a `.pkg` (the same test as 21) has a job in `release.yml` whose steps use `Mavergreen/mavericks-vm@`, or that calls a local reusable workflow (`./.github/workflows/<file>.yml`) whose steps do (comments do not co

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
