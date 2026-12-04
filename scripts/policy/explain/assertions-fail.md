# assertions-fail

State: implemented in checkout policy.

`shipyard-check` checks that shell and Bats test assertions can fail on
older Bash. A nonfinal `[[ ... ]]` or `! command` needs explicit status
handling. Conditionals consume predicate statuses, and final commands supply
the test status. The checker uses parsed commands, so a comment cannot supply
a guard.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### running-a-repo-s-tests:7 (3690–3694)

Binding: Finding:  assertions-fail: protect nonfinal [[ ]] under 10.9 bash and bare ! assertions with explicit failure (|| false or run !), portability checker bans unsafe forms.

> - **An assertion must be able to fail — on 10.9 too.** On bash < 4.1 (10.9's `/bin/bash`, which
>   pkgsrc's bats runs under) a failing `[[ ]]` that is not a test's last command does not fail the
>   test, and on any bash a bare `! cmd` never trips errexit: both read as checks and check nothing.
>   End them `|| false` (or use `run ! cmd`). `check-shell-portability.sh` bans the bare forms; it found
>   seventeen in shipyard and fourteen in ed25519, all green on 10.9 whatever the code did.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
