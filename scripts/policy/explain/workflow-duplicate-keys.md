# workflow-duplicate-keys

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:13 (3366–3366)

Binding: Finding:  workflow-duplicate-keys: check8 parses workflows rejecting duplicate keys.

> | **8.** Every workflow parses **with duplicate keys rejected** | A second `with:` on one step is legal YAML — last key wins — so ordinary parsers accept it and GitHub refuses to run the workflow. No other gate can catch it, because CI never starts |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
