# workflow-duplicate-keys

State: implemented checkout rule in `scripts/policy/rules/workflow.sh`.

`shipyard-check` parses every tracked or candidate workflow through the shared native
reader. Duplicate keys, unsupported syntax, links, unavailable files and stale source
block with exit 2; no source is executed. No workflows is explicitly not applicable.
This proves supported YAML syntax, separate from workflow event or runtime behavior.
Local and CI callers use the same installed checker and implementation.

Shared implementation: `scripts/policy/workflow/model.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:13 (3398–3398)

Binding: Finding:  workflow-duplicate-keys: check8 parses workflows rejecting duplicate keys.

> | **8.** Every workflow parses **with duplicate keys rejected** | A second `with:` on one step is legal YAML — last key wins — so ordinary parsers accept it and GitHub refuses to run the workflow. No other gate can catch it, because CI never starts |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
