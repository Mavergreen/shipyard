# repository-topic-validity

State: implemented in the explicit remote tier.

The published helper checks each observed topic for recognized spellings and valid syntax and enforces the total count. The organization profile is exempt.

Contract: Refuse retired family spellings and topic names outside lowercase a-z/0-9/hyphen, starting alphanumeric, max50 characters; at most20 topics per repo.

Intended home: `scripts/repo-topics.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### repository-topics:6 (3799–3801)

Binding: Refuse the listed retired spellings, malformed topic syntax, >50-character topics and >20 total topics through shared helper policy.

> - **Refused:** a retired spelling of a family topic (`macosx`, `mac-os-x`, `osx-mavericks`,
>   `macos-mavericks`, `macosx-mavericks`, `osx-10-9`, `macos-10-9`), and anything outside GitHub's form:
>   `a-z`, `0-9` and `-`, starting with a letter or digit, at most 50 characters, at most 20 per repo.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
