# crash-not-pass

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/run-repo-tests.sh`. Tier: runtime.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### running-a-repo-s-tests:9 (3683–3689)

Binding: Finding:  crash-not-pass: runner recognizes test shell unset/null/bad substitution death despite EXIT trap causing zero, including sourced tests/lib; checked child death not parent crash; runner self-held, manual test inspect final line.

> - **A crash is not a pass, even when it exits 0.** On 10.9, whose `sh` is bash 3.2, a script under
>   `set -eu` that dies on an unset variable (or a null `${x:?}`, or a bad substitution) exits **0** if
>   an EXIT trap then succeeds, as every test's `trap 'rm -rf "$T"' EXIT` does. So the runner does not
>   believe a `*.sh` test's status alone: when bash says the file's own shell died that way (the line
>   names the file, or a `tests/lib` helper it sources), the file FAILS. A child that died, and whose
>   status the test checked, is not the test's death. The runner holds itself to the same rule. A test
>   run by hand outside the runner has no such net: read its last line, not only its exit status.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
