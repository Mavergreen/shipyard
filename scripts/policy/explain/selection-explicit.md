# selection-explicit

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/mavergreen.sh`. Tier: runtime.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### groups-lines-and-selection:5 (2949–2952)

Binding: Finding:  selection-explicit/uninstall-complete: select explicitly moves; uninstall selected selects sole remaining member else clears, link may fill missing selection.

> - **`select` moves it.** Besides `select`, and a `link` into a group with no selection or whose
>   selected member is gone, **only `uninstall` changes a selection**: uninstalling the selected
>   member selects the one member left, if exactly one is, and otherwise clears the selection for the
>   user to choose.

### the-helper-mavergreen:7 (2972–2972)

Binding: Finding:  selection-explicit: select group prints or moves selection and swaps bare links.

> | `select <group> [<product>]` | prints the selection, or moves it: the group's bare links swap to that member |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
