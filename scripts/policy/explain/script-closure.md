# script-closure

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/script-closure.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `shipyard-consume-its-facilities-never-hand-roll-them:19` (lines 198–203): - **A product that copies scripts out of shipyard copies their closure.** `sh "$SHIPYARD_SCRIPTS/script-closure.sh" NAME...` prints, sorted, every path under `scripts/` the named scripts need at run time (themselves, what they source or run

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
