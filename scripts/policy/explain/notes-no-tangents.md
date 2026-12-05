# notes-no-tangents

State: implemented for explicit causal and historical markers in new authored change fragments.

The release-notes generator refuses a change that uses “because” as a separate
word or starts with “historically”, “originally” or “for background”. It accepts
a before-and-now account of a behavior the user can see. Standing notices,
rebuild instructions and already-published notes retain their existing behavior.
The decision that unrelated words constitute a tangent remains editorial.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:30 (1770–1770)

Binding: Finding: notes-no-tangents: no reasons/history/tangents, use before-to-now when prior behavior visible.

>   - No tangents, no reasons, no history; before → now when the old behaviour was visible.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
