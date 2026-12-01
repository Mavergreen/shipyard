# renovate-path

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

Source obligations (frozen skill at 49620af0):

- `renovate-automerge:1` (lines 569–569): ## Renovate & automerge
- `renovate-automerge:2` (lines 571–573): A consumer's Renovate config is **`.github/renovate.json`**: `{"$schema", "extends": ["github>Mavergreen/shipyard"]}` plus your upstream manager and rules. The shared preset provides `config:recommended` + `automerge: true`.
- `renovate-automerge:3` (lines 575–576): **That path, and no other.** Renovate itself accepts a config at the repo root, in `.github/`, `.gitlab/` or as `.renovaterc*`, but the family uses exactly one:
- `renovate-automerge:4` (lines 577–581): - `MavericksShipyardConfig.cmake` scaffolds `.github/renovate.json` on every configure when it is absent (opt out with `-DMAVERICKS_NO_RENOVATE_SCAFFOLD=ON`). So a repo that keeps its config anywhere else, and configures through shipyard's 
- `renovate-automerge:5` (lines 582–585): - `check-family-conventions.sh` reads only `.github/renovate.json`. Checks 4, 4b and 13 never see a config kept at the root, so such a repo is exempt from them without anyone deciding it should be. The gate now enforces the location (check 
- `renovate-automerge:6` (lines 587–588): When you find a root `renovate.json`, move it (`git mv renovate.json .github/renovate.json`); do not copy it.
- `family-conventions-checked-not-just-written-down:33` (lines 3386–3386): | **26.** No tracked Renovate config other than `.github/renovate.json` (`renovate.json`, `renovate.json5`, `.renovaterc`, `.renovaterc.json`, `.renovaterc.json5`, `.github/renovate.json5`, `.gitlab/renovate.json`, `.gitlab/renovate.json5`)

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
