# cut-release-shared

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/cut-release.sh`. Tier: remote.

Source obligations (frozen skill at 49620af0):

- `cutting-a-release:1` (lines 3695–3695): ## Cutting a release
- `cutting-a-release:2` (lines 3697–3703): **`sh scripts/cut-release.sh REPO`** cuts a release of `Mavergreen/REPO`, by a human or an agent alike. It refuses while a run of the repo's `release.yml` is queued or running on the ref; dispatches `release.yml` on `main` (`--ref` for anot
- `cutting-a-release:3` (lines 3705–3709): Use it rather than `gh workflow run` by hand: the repos' dispatch inputs differ today (six shapes across eleven repos on 2026-10-18), so the right `-f` is per repo, and a re-run of a failed release loses the ref shipyard's install action re
- `cutting-a-release:4` (lines 3711–3715): **Don't change workflow files on main while a publishing release run is in flight.** A run's token can't create a tag on the older commit it built once main's workflows have changed under it: rust's 1.99.1-mavericks.3 publish failed with a 

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
