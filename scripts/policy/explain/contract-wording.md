# contract-wording

State: the executable scope is the reviewed Drydock direct-call example.
Clarity of other contract language remains a maintainer decision.

Existing or intended home: `scripts/policy/decisions.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-transitional-decision-without-an-exit-task-is-a-permanent-one:8 (3247–3248)

Binding: Finding:  contract-wording: specify library function call when required rather than ambiguous delegation.

> - Corollary for spec wording: prefer "call the library function" over
>   "delegate to existing code". Ambiguity in a plan is executed, not queried.

## Drydock example

The specific former `macho9` subprocess dependency has an executable witness.
Drydock `v0.10.0` links the rewrite command to the `drydockcore` static library.
At source commit `2c6a30b9aca354e8caf45cc9da8e4df8289dcf8d`, the command calls
`me_run` and the core calls `mr_apply_image`. Both of those definitions are
present in the x86_64 and arm64 slices of the released executable. Drydock's
existing `tests/cli_test.sh` copies the executable into an otherwise empty
directory and independently checks the dependency, load-command and minimum
OS operations it once delegated to sibling programs. [Drydock release](https://github.com/Mavergreen/drydock/releases/tag/v0.10.0), [CLI fixture](https://github.com/Mavergreen/drydock/blob/2c6a30b9aca354e8caf45cc9da8e4df8289dcf8d/tests/cli_test.sh).

Run `sh scripts/policy/drydock-direct-core.sh ARCH CLANG22_PREFIX PACKAGE
SOURCE_TGZ [RETAINED_NATIVE_LOG]` to verify the example. The checker accepts
only the reviewed package and immutable source archive, reads the linked
definitions on both architectures, and inspects direct instructions from
`main` through `me_run`, `me_statements` and `me_apply` to
`mr_apply_image`. Select `x86_64`, `arm64` or `all` as supported by the
trusted disassembler. An optional version-bound transcript preserves the
native Mavericks execution evidence for the seven empty-directory assertions.
The check reads the package and transcript without installing or running
the packaged program.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
