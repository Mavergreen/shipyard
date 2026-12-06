# self-tooling-tested

State: implemented for Shipyard's own release workflow.

Runner: `scripts/policy/workflow/self-tooling.sh`. Tier: workflow.

Shipyard publishes and scans through its tracked local reusable workflows.
The caller passes `${{ github.sha }}` as `shipyard-ref`. Both workflows use
it for their tooling checkout. Publication depends on the successful scanner
and local strict Linux jobs. The Linux job tests the same release checkout.

```sh
sh scripts/policy/workflow/self-tooling.sh --root . --out /tmp/shipyard-self-tooling.tsv
```

Evidence: `tests/policy-self-tooling-test.sh` checks the actual workflow
sources and mutations of their references and gates. The strict Linux suite
runs `tests/check-host-tools-test.sh`, which requires host declarations in
Shipyard's own tree.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### publishing-a-release:12 (1581–1586)

Binding: Finding: self-tooling-tested: release tooling product publishes using local workflows at same tested commit, including inner shipyard-ref checkout, not previous @v1.

> - **A repo that ships the tooling publishes itself with the commit under test, not with `@v1`.**
>   shipyard's own `release.yml` reaches `publish-release.yml` and `scan-for-key.yml` by a local `uses:`
>   path, and pins their inner checkout to the same commit (`shipyard-ref`). Publishing through `@v1`
>   would ship a version using the *previous* version's tooling, which by construction cannot catch a
>   defect in the tooling being shipped. The same reasoning applies to any repo whose release artifacts
>   are what the release process runs on.

### family-conventions-checked-not-just-written-down:76 (3595–3597)

Binding: Finding:  host-tools-declared/self-tooling-tested: opt-in if any script declares, otherwise print unadopted; --required fails unadopted and shipyard uses it.

> - **Opt-in by declaring.** A repo where no script declares a host passes and prints that it has not
>   adopted the split. `--required` makes that a failure. shipyard's own test suite runs it that way, so
>   shipyard cannot quietly un-adopt.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
