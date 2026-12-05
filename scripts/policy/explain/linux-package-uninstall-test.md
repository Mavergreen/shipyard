# linux-package-uninstall-test

State: implemented through the installed helper's uninstall operation.
The portable fixture builds and expands a Shipyard package, applies its
payloads and postinstall scripts to a disposable root, and uses the
packaged helper to uninstall it. It verifies both Stevedore discovery
paths and compares the remaining files with a base-only installation.
The Linux run covers installation and uninstall with the portable reader.

Implementation: `scripts/pkg_read.sh` and `scripts/mavergreen.sh`.
Tier: installed helper operation.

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
