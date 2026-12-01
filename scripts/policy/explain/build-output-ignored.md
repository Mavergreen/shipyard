# build-output-ignored

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

Source obligations (frozen skill at 49620af0):

- `family-conventions-checked-not-just-written-down:22` (lines 3375–3375): | **7d.** Every build output dir the repo writes IS ignored | The mirror of the above. tailscale configured its updater with `cmake -S updater -B build/updater`, a path the shared presets never name, so nothing connected it to `.gitignore`:

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
