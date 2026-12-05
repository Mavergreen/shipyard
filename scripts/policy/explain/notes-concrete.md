# notes-concrete

State: implemented for the explicit wording rule below.

Existing or intended home: `scripts/release-notes.sh`. Tier: decision.

For a prospective changes/<slug> fragment, the shared release-note
operation refuses the whole words “various”, “some” and “improvements”,
regardless of case. Choosing the concrete command, menu item or program
is an editorial decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:29 (1769–1769)

Binding: Finding: notes-concrete: name concrete command/menu/program, avoid vague various/some/improvements.

>   - Concrete: name the menu item, command or program; no "various", "some", "improvements".

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
