# repository-topics-audit

State: implemented in the explicit remote tier.

The repository settings audit reads all visible organization repositories and their topic metadata through one paginated enumeration. It rejects a failed or partial read and sends each exact topic set to the native topic rule. Subject-topic advice appears in the report and preserves a passing outcome.

Contract: Audit topic drift for all selected repositories from the existing single repository enumeration, without a duplicate crawl. Preserve helper outcomes and revisit vocabulary when kinds do not fit or actual topic searches show different usage.

Intended home: `scripts/audit-repo-settings.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.
The historical command spelling predates the current paginated repository endpoint.

### repository-topics:2 (3785–3788)

Binding: GitHub holds topic state; one shared native helper defines and checks family/kind/subject rules. Subject preference is distinct from required-topic hard failures.

> **Every family repo carries GitHub topics that say it is ours, what kind of thing it is, and what it
> is**, so someone searching GitHub for a Mavericks build of a tool finds it. GitHub itself holds each
> repo's topics; shipyard holds only the rule, in `scripts/repo-topics.sh`, which prints the lists below
> and checks a repo's set.

### repository-topics:8 (3804–3809)

Binding: Create validates kind/subjects+family before creation; settle reads topics and names corrective gh command on failure; audit reuses one enumeration. Preserve warning-only subject absence and source revisit conditions.

> `create` takes the kind and the subjects and adds the family topics, refusing before it creates
> anything when the set breaks the rule. `settle` ends by reading the repo's topics and exits 1, naming
> `gh repo edit Mavergreen/NAME --add-topic ...`, when they break it. `audit-repo-settings.sh` reports
> every repo whose topics break it, from the one `gh repo list` it already makes. **Revisit when** a
> repo fits no kind, or two kinds equally (add a kind, or split the repo), or when GitHub's own topic
> search shows the family topics are not the ones people use.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
