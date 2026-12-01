# app-package-grants

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `fleet:configure`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### creating-a-family-repo:6 (3774–3776)

Binding: Finding:  app-package-grants: maintainer manually grants VM images package write for VM users and pins-bot installation for pins workflow where API cannot.

> 4. By hand, since GitHub's API cannot set them, as the script reminds you: Write on the org's
>    `mavericks-vm-images` package for a repo whose workflow runs `Mavergreen/mavericks-vm`, and the
>    `mavergreen-pins-bot` installation for one that runs the pins bot.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
