# target-version

State: implemented for a selected package and its installed target manifest.

Runner: `scripts/policy/target-installed-version.sh`. Tier: runtime.

The shared macOS product installer checks the target manifest against the
version in the selected package before recording an installation. Its fixtures
cover a successful installer exit with an older manifest, a missing manifest,
and a valid package whose manifest version differs from its release tag.

Run `sh scripts/policy/target-installed-version.sh PKG TARGET_ROOT
EXPECTED_VERSION` to check the selected package and installed manifest against
the version supplied by the caller. The receipt records both hashes and the
product identity. A release guest still needs evidence that its workflow
installed its own package and used this check before the smoke suite.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### acceptance-on-real-10-9:7 (2528–2529)

Binding: Finding:  target-version: smoke asserts installed manifest equals version just installed to catch stale install.

> - the smoke is keyed to the version the job installed: it asserts the installed manifest's version
>   equals it, so a 10.9 box with an older install fails for the right reason;

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
