# tree-clean-paired

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/assert-tree-clean.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `family-conventions-checked-not-just-written-down:77` (lines 3567–3568): **19. A repo whose CI builds must CALL the out-of-tree assertion.** `--record` before the build, a bare call after it:
- `family-conventions-checked-not-just-written-down:78` (lines 3570–3574): ```yaml - run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh" --record # ... the repo's build, whatever it is ... - run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh" ```
- `family-conventions-checked-not-just-written-down:79` (lines 3576–3584): The assertion asks what the source tree looks like **after** a build, never how the build ran, so one mechanism covers all six build shapes in this family and a build system nobody has invented yet. The check requires the *call*, not a buil
- `family-conventions-checked-not-just-written-down:80` (lines 3586–3589): Both halves are required, and the gate checks for both: `--record` on its own returns 0 unconditionally, so a repo that calls only that half has adopted the half of the contract that can never fail. The gate matches the call *shape*, so a s
- `family-conventions-checked-not-just-written-down:81` (lines 3591–3591): **The `.mavericks-intree` allowlist**, for the in-tree writes a repo genuinely needs:
- `family-conventions-checked-not-just-written-down:82` (lines 3593–3593): - One entry per line. Everything after `#` is a comment; the reason for the entry belongs there.
- `family-conventions-checked-not-just-written-down:83` (lines 3594–3595): - The file must be **tracked by git**. An untracked one is ignored — with a warning — because an allowlist a build step wrote for itself is not a reviewed allowlist.
- `family-conventions-checked-not-just-written-down:84` (lines 3596–3597): - An entry ending in `/` is a **prefix** match. `dist/` exempts the entire subtree beneath it, and nothing written anywhere under it is ever reported.
- `family-conventions-checked-not-just-written-down:85` (lines 3598–3601): - An entry without the trailing slash is an **exact** match on a single path. `dist` allows a file literally named `dist` and matches nothing inside a directory of that name — so a directory written without its slash allows nothing at all. 
- `family-conventions-checked-not-just-written-down:86` (lines 3602–3602): - A repo with no such file allows nothing, which is the right default.
- `family-conventions-checked-not-just-written-down:87` (lines 3604–3609): **Prefer the narrowest entry that works**, and know what a subtree entry costs. shipyard and clang both declare `dist/` and both run the bare assertion at the *end* of the build job: packaging, signing and appcast therefore all run inside t

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
