# action-version-known

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/resolve-action-version.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `shipyard-consume-its-facilities-never-hand-roll-them:11` (lines 150–157): **A GitHub Action's own checkout has no `.git`.** The runner unpacks an action as a tarball, not a clone, so anything inside `install@v1` that tries to derive a version by reading tags (`release-version.sh`'s normal method) finds no reposit

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
