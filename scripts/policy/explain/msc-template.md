# msc-template

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/templates/msc.sh`. Tier: checkout.

Source obligations (frozen skill at 49620af0):

- `shipyard-consume-its-facilities-never-hand-roll-them:17` (lines 189–196): - **After `install@v1`, use `$SHIPYARD_SCRIPTS`** — the action exports the installed scripts dir. **Everywhere else, source `msc.sh`**: copy `$SHIPYARD_SCRIPTS/templates/msc.sh` to your repo's `build/msc.sh` and `. build/msc.sh`. It honours
- `shipyard-consume-its-facilities-never-hand-roll-them:18` (lines 197–197): - Reuse a sibling checkout of shipyard locally; don't duplicate its logic.
- `family-conventions-checked-not-just-written-down:27` (lines 3380–3380): | **17.** A repo's **committed** `build/msc.sh` (or `./msc.sh`) equals `$SHIPYARD_SCRIPTS/templates/msc.sh` **byte for byte** | It is the one piece each product carries in order to find shipyard. Eleven hand-kept copies had drifted into thr

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
