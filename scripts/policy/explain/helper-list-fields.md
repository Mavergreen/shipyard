# helper-list-fields

State: implemented by the installed `mavergreen list` command. It reads
product, group, line, version and selected state from the supplied target
volume. Missing lines display a dash. Invalid or missing required fields
fail the operation before it prints any inventory rows.

Contract: The helper list command emits one line per installed product with short name, group, line or dash, version and selected state.

Implementation: `scripts/mavergreen.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-helper-mavergreen:8 (2973–2973)

Binding: Finding:  NEW helper-list-fields: list one line per installed product with short/group/line or dash/version/selected.

> | `list` | one line per installed product: short name, group, line (`-` for none), version, `selected` |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
