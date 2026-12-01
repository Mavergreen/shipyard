# no-tag-trigger

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

Source obligations (frozen skill at 49620af0):

- `family-conventions-checked-not-just-written-down:45` (lines 3398–3398): | **40d.** No workflow in `.github/workflows/` has `tags:` or `tags-ignore:` under `on: push`. A release is a push to `main` or a `workflow_dispatch`. No deviation or grandfathered line excuses it | A pushed tag is a hand-chosen version tha

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
