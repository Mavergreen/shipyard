# repository-topics-settle

State: implemented in the explicit remote tier.

The public setup command checks the exact current topic set after settle through the native topic rule. Topic drift exits nonzero and names the corrective command. A missing descriptive subject appears as advice.

Contract: Settle reads current topics and exits1 with a corrective gh repo edit command when required policy fails; no-subject warning remains a pass.

Intended home: `scripts/setup-family-repo.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### repository-topics:8 (3804–3809)

Binding: Create validates kind/subjects+family before creation; settle reads topics and names corrective gh command on failure; audit reuses one enumeration. Preserve warning-only subject absence and source revisit conditions.

> `create` takes the kind and the subjects and adds the family topics, refusing before it creates
> anything when the set breaks the rule. `settle` ends by reading the repo's topics and exits 1, naming
> `gh repo edit Mavergreen/NAME --add-topic ...`, when they break it. `audit-repo-settings.sh` reports
> every repo whose topics break it, from the one `gh repo list` it already makes. **Revisit when** a
> repo fits no kind, or two kinds equally (add a kind, or split the repo), or when GitHub's own topic
> search shows the family topics are not the ones people use.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
