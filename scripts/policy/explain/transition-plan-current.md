# transition-plan-current

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/policy/decisions.sh`. Tier: decision.

Source obligations (frozen skill at 49620af0):

- `a-transitional-decision-without-an-exit-task-is-a-permanent-one:1` (lines 3180–3180): ## A "transitional" decision without an exit task is a permanent one
- `a-transitional-decision-without-an-exit-task-is-a-permanent-one:2` (lines 3182–3186): When a review accepts something as transitional — "for now", "until X is factored out", "a defensible first step" — **that acceptance must create a task, with the exit condition written down.** Otherwise the transitional state becomes the p
- `a-transitional-decision-without-an-exit-task-is-a-permanent-one:3` (lines 3188–3198): The case that produced this rule: macho-tools' `macho9` CLI was specified as "one library, one multi-call CLI". Its plan told the implementer each verb should be "delegating to existing code" — wording that permits calling a library functio
- `a-transitional-decision-without-an-exit-task-is-a-permanent-one:4` (lines 3200–3204): Every step of that was correct. The result was still wrong: two plans later, `macho9` was still a delegator, and a follow-up plan to replace those tools with wrappers onto `macho9` turned out to describe a **cycle** — the wrapper would call
- `a-transitional-decision-without-an-exit-task-is-a-permanent-one:5` (lines 3206–3208): - **Name the exit condition when you accept the compromise**, not later: "delegate by subprocess until `ordinals` is extracted; then convert" is a task. "Defensible for now" is not.
- `a-transitional-decision-without-an-exit-task-is-a-permanent-one:6` (lines 3209–3210): - **Put it in the plan, not only in the review.** Reviews are read once; plans are executed.
- `a-transitional-decision-without-an-exit-task-is-a-permanent-one:7` (lines 3211–3214): - **A later plan that assumes the transitional thing is finished is the failure mode.** The follow-up plan here was written against what the CLI was *specified* to be rather than what it *was* — and only a whole-branch review reading the ac
- `a-transitional-decision-without-an-exit-task-is-a-permanent-one:8` (lines 3215–3216): - Corollary for spec wording: prefer "call the library function" over "delegate to existing code". Ambiguity in a plan is executed, not queried.

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
