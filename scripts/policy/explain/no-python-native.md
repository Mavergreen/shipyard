# no-python-native

State: implemented for declared Mavericks workflow shell source review.

Run `native-guest-tools.sh ROOT` against a Git checkout to measure both guest
tool rules against the same tracked snapshot. Exit 1 reports a measured
violation. Exit 2 reports an unavailable or indeterminate measurement. The
report identifies the snapshot and carries the per-rule results.

The native shell policy measures direct Python 3 commands in Mavericks VM
inputs and steps whose shell is Mavericks. It follows literal checkout-relative
shell scripts, including direct executable paths without a suffix, when their
working directory remains bound to the checkout and
checks each dependency against the frozen authored snapshot. Missing, untracked
or unbound dependencies in that scope block the proof. Hosted CI steps stay
outside the guest measurement. A dynamic shell operand, inline shell command,
or eval blocks the static result. External build tools and other dynamic
execution still need native evidence.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-build-must-also-run-natively-on-10-9:6 (379–379)

Binding: Finding:  no-python-native: native 10.9-executed operations cannot require python3.

> - **No `python3`.** 10.9 ships Python 2 only.

### the-build-must-also-run-natively-on-10-9:9 (390–392)

Binding: Finding:  host-guard-explicit: mark CI-only modern-tool scripts; portable-shell/no-python-native apply to scripts shared with native 10.9. CI-only scope permits modern tools.

> Scripts that only ever run **in CI** (the conventions gate, release-notes generation, the publish path)
> may use `python3`, `sort -V`, and modern tools freely — but say so, so the next person knows which side
> of the line a script is on. When a script must work in both places, the 10.9 constraint wins.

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
