# target-suites

State: implemented for source-bound raw release program observations and supported whole-suite guest workflows.

`shipyard-check --runtime` verifies the shared runner's complete selected
plan against the tracked tests, release distribution and native host receipt.
The workflow reader's `test-discovery --guest --workflow FILE` command checks
the same-job checkout and copy of the official installed Shipyard scripts.
It verifies the copied whole-suite command in the guest's shell step.

The supported guest forms are the direct shared runner and the registered
Aqua launcher route. Other shell control flow requires a bound runtime
receipt or a supported source recipe.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### acceptance-on-real-10-9:9 (2531–2533)

Binding: Finding:  target-suites: run repository tests in guest using copied shipyard scripts, where tests exist.

> - the repo's own tests run, where it has any: `cp -R "$SHIPYARD_SCRIPTS" .shipyard-scripts` on the
>   runner, then `SHIPYARD_SCRIPTS=$PWD/.shipyard-scripts sh .shipyard-scripts/run-repo-tests.sh` in
>   the guest.

### acceptance-on-real-10-9:11 (2538–2544)

Binding: Finding:  no-python-native/no-clt-native/target-suites: stock guest lacks python3 and git/Mach-O CLT tools; argument-dependent bare shell test exits77, helper actual /usr/local/bin path, export pinned llvm tool overrides.

> **Known traps on stock 10.9:** there is no `python3`; `git` is a CLT stub, so no `git ls-files`; and
> a test that needs arguments only ctest passes must exit 77 without them, not 1, since
> `run-repo-tests.sh` runs every `tests/*.sh` bare. The `mavergreen` helper is
> `/usr/local/bin/mavergreen`, not under `/usr/local/mavergreen/bin` (longboat's first VM run, 2026-10-19).
> `otool`, `lipo`, `nm` and `strings` are CLT stubs there too: export clang22's `llvm-otool`, `llvm-lipo`,
> `llvm-nm` and `llvm-strings` as OTOOL, LIPO, NM and STRINGS, which the compat guard and shipyard's
> Mach-O scripts read (clang-22's first VM run, 2026-10-19).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
