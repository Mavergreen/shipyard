# no-cmake-user-registry

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

Source obligations (frozen skill at 49620af0):

- `family-conventions-checked-not-just-written-down:26` (lines 3379–3379): | **16.** Nothing tracked reads the CMake **user package registry** (`~/.cmake/packages`) | the `shipyard-cmake` launcher supplies shipyard's prefix and nothing writes that registry any more, so a script reading it reads a file that is no l

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
