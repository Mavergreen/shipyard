# version-rechecked

State: implemented for the shared reusable publisher.

Runner: `scripts/policy/workflow/publisher-retry.sh`. Tier: workflow.

The publisher must check out the caller at the target ref with full history
and invoke Shipyard's release version validator in publishing mode. Every
release attempt uses that same target, tag and notes file. The native
scenario check requires the first attempt to be reachable after verification
and every release attempt to be skipped when version verification or either
required checkout fails.

```sh
sh scripts/policy/workflow/publisher-retry.sh --contract version-rechecked --workflow .github/workflows/publish-release.yml --out /tmp/publisher-version.tsv
```

Evidence: `tests/policy-publisher-version-test.sh` checks the production
workflow and mutated target, checkout, gate and publication steps.
`tests/check-release-version-test.sh` exercises runtime derivation and
committed-note refusals against temporary repositories.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:12 (819–822)

Binding: Finding:  existing-tag-refused/version-rechecked: concurrent counter derivations can collide; later publish refuses, next shipping push includes both, rename notes to new N; retain unreleased-change revisit.

> - **`counter`: two quick pushes can derive the same N.** Both runs see the same last tag; the later
>   one is refused at publish (the tag exists), and the next shipping push releases both changes under
>   the next N. Notes committed under the refused N must then be renamed to the N that push derives.
>   Revisit if a refused run ever leaves a change unreleased after the next shipping push.

### publishing-a-release:4 (1521–1522)

Binding: Finding: version-rechecked/notes-required: publisher rederives version at target commit and rejects mismatch or missing committed notes before upload.

>   `publish-release.yml` re-derives the version at the commit it publishes and refuses a mismatch, or a
>   version with no committed notes, before any upload.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
