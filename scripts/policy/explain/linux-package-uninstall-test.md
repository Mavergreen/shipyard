# linux-package-uninstall-test

State: planned; no executable enforcement is claimed.

Contract: Run the complete package test, including postinstall and uninstall, on Linux. Provide pinned STEVEDORE for manifest reading; never suppress the uninstall half for lack of Apple readers.

Intended home: `scripts/pkg_read.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:6 (102–105)

Binding: Updater builds with clang22 on all three hosts; package tests use the portable reader and include Linux postinstall/uninstall with STEVEDORE.

>   The updater is no exception: `build_updater.sh` builds it on Linux, a modern Mac and 10.9 alike
>   ("The updater builds with clang22"). Package tests read the pkg with `pkg_read.sh` (`list`, `facts`,
>   `plist`, `payload`), never `pkgutil`, `lsbom` or PlistBuddy, so they run on Linux too.
>   The package test runs in full on Linux, uninstall included: export `STEVEDORE` (from `fetch_stevedore.sh`) and the pkg's postinstall and `$ROOT/usr/local/bin/mavergreen --root "$ROOT" uninstall SHORT` read the manifest with it.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
