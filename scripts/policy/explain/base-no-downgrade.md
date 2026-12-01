# base-no-downgrade

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/build-base-component.sh`. Tier: runtime.

Source obligations (frozen skill at 49620af0):

- `the-base-component-dev-mavergreen-base:1` (lines 2995–2995): ### The base component, `dev.mavergreen.base`
- `the-base-component-dev-mavergreen-base:2` (lines 2997–3005): **Every product archive carries the helper, as the component `dev.mavergreen.base`, listed first**, so any single product installs on a clean box. `set_install_floor.sh` adds it — built by `build-base-component.sh` from the packaging shipya
- `the-base-component-dev-mavergreen-base:3` (lines 3007–3012): **The base never downgrades.** Its payload is only staged, under `.base/<version>/`; its postinstall installs the helper and the `paths.d`/`manpaths.d` entries only over a missing helper, a missing or malformed `installed-version`, or an ol

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
