# legacy-grandfather-burndown

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

Source obligations (frozen skill at 49620af0):

- `family-conventions-checked-not-just-written-down:1` (lines 3335–3335): ## Family conventions (checked, not just written down)
- `family-conventions-checked-not-just-written-down:2` (lines 3337–3340): `sh "$SHIPYARD_SCRIPTS/check-family-conventions.sh"` runs in every product repo's CI and **fails the build** on any of these. It exists because seven repos started from one shape and drifted into two publishers, four concurrency policies, t
- `family-conventions-checked-not-just-written-down:3` (lines 3342–3350): **"On a non-comment line" matters, and it is checked for, not assumed:** every presence question below goes through a shared `ci_mentions()`/`strip_arg()` helper that drops whole-line comments first (a trailing inline comment on a line that
- `family-conventions-checked-not-just-written-down:4` (lines 3352–3356): **This table is the checks' authority, not the script's comments.** `check-family-conventions.sh` used to label each check with its own numbered `# 1.`, `# 2.` header; the comments sweep (2026-09-13) removed them along with every other unre
- `family-conventions-checked-not-just-written-down:5` (lines 3358–3358): | Check | Why it is a gate |
- `family-conventions-checked-not-just-written-down:6` (lines 3359–3359): |---|---|
- `family-conventions-checked-not-just-written-down:47` (lines 3401–3424): **Grandfathered findings.** `scripts/conventions-grandfathered` holds one `<check> <repo> <job|path>` line per finding that predates checks 21 (widened), 35, 36, 37, 38, 39 and 41, conformance's `cxxabi` and `no-standalone`, and check 10's 

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
