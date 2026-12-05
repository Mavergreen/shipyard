# notes-location

State: implemented for explicitly titled standing documentation in the generated and published body.

Runner: `scripts/policy/notes-location.awk`. Tier: operation.

The release-body validator rejects standalone Markdown and simple HTML headings for installation,
install steps, usage, and known limits or limitations. Fenced examples and
release-specific change headings remain valid. The generator strips the retired
human-edit mark and the validator refuses a body that still carries it. The placement of untitled prose remains an editorial judgment.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:31 (1772–1774)

Binding: Finding: notes-location/notes-generator-only: limits/install/usage belong in README, retired human-edit marker neither required nor written and body containing it refused.

>   Known limits, install steps and usage belong in the repo's README, not in a release. The human-edit
>   mark `<!-- edited by a human -->` is retired: `release-notes.sh` neither requires nor writes it, and
>   `check-release-notes.sh` still refuses a body that carries it.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
