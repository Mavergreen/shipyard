# notes-link-rendering

State: implemented. The native generator emits one Markdown link from a syntactically valid HTTP or HTTPS destination. The appcast renderer consumes that link as an HTML anchor.

Existing or intended home: `scripts/upstream-notes.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-new-upstream-links-upstream-s-own-notes:12 (1989–1990)

Binding: Finding: notes-link-rendering: use markdown [text](scheme:url) and ### headings, not bare URLs in appcast notes.

> - `gen_appcast.sh` renders `[text](scheme:url)` and `### ` headings for the Sparkle `<description>`;
>   write notes links in that form, not as bare URLs.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
