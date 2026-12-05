# notes-user-effect

State: implemented for the explicit wording rule below.

Existing or intended home: `scripts/release-notes.sh`. Tier: decision.

For a prospective changes/<slug> fragment, the shared release-note
operation refuses the generic “Fixed an issue where” opener regardless
of case. Identifying an actual reader-visible effect or action is an
editorial decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:27 (1766–1767)

Binding: Finding: notes-user-effect: lead sentence with user-visible effect or action.

>   - Lead with the effect on the user, or the action they take: "Stop now stays stopped until you start
>     Docker again." not "Fixed an issue where...".

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
