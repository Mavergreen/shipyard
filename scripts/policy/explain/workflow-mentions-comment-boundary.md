# workflow-mentions-comment-boundary

State: implemented for workflow operation presence in checkout policy and legacy family checks.

Contract: Workflow presence checks ignore whole-comment lines, retain real code with trailing comments, and do not accept quoted prose alone as an actual operation.

Runner: `shipyard-check` binds workflow source through
`scripts/policy/rules/workflow.sh`. The family gate uses the same typed
presence reader for its test, notes, signing, source-tree and packaging
questions. It reads reusable references and action inputs from YAML and
reads shell calls, flags and output redirections from command positions.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:3 (3374–3382)

Binding: Finding:  NEW workflow-mentions-comment-boundary: presence helpers ignore whole-comment lines but retain real code with trailing comments, prevent both false presence and false rejection.

> **"On a non-comment line" matters, and it is checked for, not assumed:** every presence question below
> goes through a shared `ci_mentions()`/`strip_arg()` helper that drops whole-line comments first (a
> trailing inline comment on a line that also carries code still counts — dropping the whole line would
> also drop a real `--out`). Unfiltered, this family's own habit of documenting a rule right in the
> workflow it governs makes it wrong in both directions: an appended `# never: cp
> release-notes/README.md dist/RELEASE_NOTES.md` turned a correct openssh red, and magic-trackpad2's five
> comment-only mentions of `release-notes.sh` kept the gate printing "ok" after its one real invocation
> was replaced by `:`. A gate a maintainer reddens by writing the rule down is the check-7d failure of
> 2026-09-09 again, and `@v1` carries either direction to twelve other repos within minutes.

Run `shipyard-check --list` for the current registry state.
