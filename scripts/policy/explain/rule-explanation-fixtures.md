# rule-explanation-fixtures

State: implemented as a checkout check of policy source.

Runner: `scripts/policy/rules/registry-metadata.sh`. Tier: checkout.

Policy checkouts must track each rule’s explanation with its registry row.
Implemented rows also require their named runner and fixture suite as
nonempty tracked regular files. The registry parser checks the declarations
and leaves candidate code unexecuted. Fixture outcomes and the accuracy of
explanations are verified through the separate test and review commands.

Evidence: `tests/policy-rule-metadata-test.sh` exercises the public check
with tracked files, an untracked fixture and a symlink in place of an
explanation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:4 (3384–3388)

Binding: Finding:  rule-explanation-fixtures: source table is check authority, use fail messages and explicit SKILL check citation, not removed script headers.

> **This table is the checks' authority, not the script's comments.** `check-family-conventions.sh` used
> to label each check with its own numbered `# 1.`, `# 2.` header; the comments sweep (2026-09-13) removed
> them along with every other unreasoned comment in the file. A check is now identified by its `fail()`
> message and, where it needs to cite an authority, a `# spec: SKILL.md "Family conventions" check N`
> pointing back into the row below — so this table, not the script, is where a check number is defined.

### family-conventions-checked-not-just-written-down:92 (3660–3661)

Binding: Finding:  rule-explanation-fixtures: add new check and its source rule in same commit.

> Adding a check is cheap; adding one **without its rule here** is a trap for the next person. Land both
> in the same commit.

Run `shipyard-check --root ROOT` for checkout results.
