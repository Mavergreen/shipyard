# repackage-owner-key

State: implemented in the native repackage decision with the same selector grammar as ingredient notes. A changed ingredient in a shared file can dispatch when the selected own-upstream key stays on its previous value.

Contract: Own-upstream paths may select file:KEY when one pin file contains both own and ingredient keys; use the same ownership classification in release-state, trigger and notes calculations.

Intended home: `scripts/ingredient-pins.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:29 (900–903)

Binding: Finding: NEW repackage-owner-key: own-upstream-paths may specify file:KEY when shared pin file contains own and ingredient pins, avoiding skipped or duplicate repackage.

> - **Repackage ownership can be declared by KEY, not just by path**: `own-upstream-paths:
>   "pins.env:SWIFT_VERSION"`. Use it when a repo keeps its own-upstream pin and its ingredient pins in
>   one file — declaring the whole file own-upstream skips every repackage, and declaring it not-own
>   publishes twice (`-mavericks.1` from the push, `.2` from the dispatched repackage).

### consuming-a-mavergreen-toolchain-auto-propagation:5 (2006–2013)

Binding: Finding: EXAMPLE YAML canonical consuming-a-mavergreen-toolchain-auto-propagation:4; main pin paths, actions write, shared caller and own-upstream exclusions are substantive requirements.

>   ```yaml
>   on: { push: { branches: [main], paths: [ <ingredient pin files, e.g. components/golang/version> ] } }
>   jobs:
>     repackage:
>       permissions: { actions: write }   # dispatch release.yml — reusable perms can't be elevated by the callee
>       uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
>       with: { own-upstream-paths: <path(s) meaning a NEW own upstream → N=1, excluded; omit if none> }
>   ```

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
