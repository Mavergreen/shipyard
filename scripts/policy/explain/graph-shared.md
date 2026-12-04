# graph-shared

State: implemented in the shared graph operation.

`family-graph.sh` reads the validated product registry and the same declared-state parser used by release tooling. It emits the edges, diamonds and cycles deterministically. A skipped repository or unmapped declaration produces the available graph with the explicit incomplete exit and a diagnostic.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:60 (3521–3523)

Binding: Finding:  graph-shared: family-graph prints consumer-to-ingredient plus diamond/cycle; incomplete skipped/unmapped graph still prints but exits3 and reports omissions.

> `sh "$SHIPYARD_SCRIPTS/family-graph.sh" [--from-dir DIR]` prints the family's ingredient graph
> (`consumer -> ingredient`, then `DIAMOND` and `CYCLE` lines); it exits 3 when the graph is incomplete
> (a repo skipped or a name unmapped, listed on stderr), though the graph still prints.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
