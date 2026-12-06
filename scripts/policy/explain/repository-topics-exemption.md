# repository-topics-exemption

State: implemented in the explicit remote tier.

The published helper exempts the organization profile `.github`. Its topic checks are not applicable. For every other declared repository, this check reports `required` independently of the topic inventory. The aggregate, family, kind, validity and subject checks continue to use their own topic observations.

Contract: Only the organization profile repository .github is exempt from repository-topic requirements.

Intended home: `scripts/repo-topics.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### repository-topics:7 (3802–3802)

Binding: Exempt only .github, the organization profile repository.

> - **Exempt:** `.github`, the org's profile repo.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
