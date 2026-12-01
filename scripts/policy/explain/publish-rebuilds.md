# publish-rebuilds

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/same-tree-green.sh`. Tier: workflow.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### skip-a-build-of-a-tree-that-is-already-green:2 (1315–1319)

Binding: Finding: same-tree-reuse/publish-rebuilds: only nonpublish may reuse matching tree, workflow blob, shipyard version and all required green jobs; successful push/PR stamp artifact; any uncertainty/API error builds.

> **A run that will not publish skips its build jobs when an earlier run of the same tree is already
> green; a publishing run always builds.** The `same-tree` action, called in the `version` job after
> `install@v1`, stamps the run `same-tree.<tree>.<workflow blob>.<shipyard version>`. A push or PR run
> that concluded success, carries that stamp and has every required job green is reused; a run that
> builds leaves the stamp as an artifact. Any doubt, an API error included, builds.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
