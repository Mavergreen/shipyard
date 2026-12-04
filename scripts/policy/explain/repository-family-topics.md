# repository-family-topics

State: implemented in the explicit remote tier.

The published helper checks the five mandatory family topics in the exact observed set. The organization profile is exempt.

Contract: Require all five family topics: mavergreen, mavericks, macos, osx and retrocomputing.

Intended home: `scripts/repo-topics.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### repository-topics:3 (3790–3791)

Binding: All five literal family topics are mandatory.

> - **Required, all five family topics:** `mavergreen`, `mavericks`, `macos`, `osx`, `retrocomputing`
>   (the spellings people search; `mavericks` is the one 10.9 spelling in use).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
