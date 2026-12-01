# arch-declared

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-artifact-conformance.sh`. Tier: artifact.

Source obligations (frozen skill at 49620af0):

- `mavergreen-project-conventions:6` (lines 38–52): **x86_64 by default; arm64 only with a reason.** A product exists for Mavericks, so it ships x86_64 only. An arm64 slice is a deviation, declared in `INGREDIENTS.md` as `- arm64:<glob>: <reason>`, and it is warranted only when the thing is 

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
