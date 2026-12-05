# repo-bootstrap-branch

State: planned migration; this entry does not claim portable enforcement.

A successful paginated branch inventory now supplies the setup command’s evidence for the presence or absence of `main`. An unavailable or inconsistent inventory stops settle before it writes settings.

Existing or intended home: `fleet:configure`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### creating-a-family-repo:4 (3761–3765)

Binding: Finding:  repo-bootstrap-branch: push history first to branch and prove only workflows that trigger there, then main; workflow list/dispatch may be absent before main, not stuck.

> 2. Push the history to a branch first and let CI go green there (see "Propose a branch when only CI
>    can prove it"), then push `main`. A workflow whose triggers all name `main` runs on no other
>    branch, and GitHub lists no workflow until one has run: so `actions/workflows` counting 0 and
>    `workflow_dispatch` returning 404 before `main` exists is expected, not a stuck repo (dmg-codecs,
>    2026-11-26). Only a workflow that triggers on the first-push branch can go green there.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
