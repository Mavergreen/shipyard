# moving-tag-after-publish

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `.github/workflows/release.yml`. Tier: workflow.

Source obligations (frozen skill at 49620af0):

- `shipyard-consume-its-facilities-never-hand-roll-them:16` (lines 177–188): - `@v1` is the **moving major tag**; Renovate's native github-actions manager tracks it — **no custom manager, no SHA pin, no marker comment** for it. It moves **automatically**: shipyard's `release.yml` runs on every push to `main`, derive

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
