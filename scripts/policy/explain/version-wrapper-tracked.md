# version-wrapper-tracked

State: implemented in the checkout check for the canonical version wrapper.

Runner: `scripts/policy/rules/workflow.sh`. Tier: checkout.

A direct shell invocation of root `build/version.sh` in an authored
workflow requires that wrapper to be present as tracked regular source.
The native workflow reader selects the executable step text and the shared
shell lexer finds the command, including an invocation inside command
substitution. An untracked or ignored wrapper cannot satisfy the check.
An unresolved shell or working directory blocks a matching missing-wrapper
check. An actual shell directory change at or before an otherwise root
call also leaves the root unresolved. The ordinary family gate uses this
query for proven root calls when the checkout lacks a regular tracked root
wrapper.

Ordinary Check 7c also asks Git whether `build/version.sh` is ignored if
the file exists or a workflow indicates a wrapper call. An already tracked
wrapper stays visible in the index. Keep new wrappers trackable by ignoring
only build outputs such as `/_build/` and `build/work/`.

Evidence: `tests/policy-version-wrapper-tracked-test.sh` checks a quoted
mention, an ignored local copy, a tracked wrapper and working-directory
resolution through the public checkout command.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:21 (3406–3406)

Binding: Finding:  version-wrapper-tracked: check7c wrapper build/version.sh not gitignored where used; ignore outputs not source build directory.

> | **7c.** `build/version.sh` is **not** git-ignored, where the repo uses the wrappers | The version wrappers live in COMMITTED `build/*.sh`. A too-broad ignore (`build/`, `build*/`) makes `git add` skip them without a word: everything works locally and only CI's fresh checkout fails, far from the cause. Ignore build OUTPUT dirs (`/_build/`, `build-*/`, `build/work/`) — never `build/` itself |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
