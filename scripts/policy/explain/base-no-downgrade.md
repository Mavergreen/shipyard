# base-no-downgrade

State: implemented in the generated base postinstall. The portable fixture runs the generated script on disposable target volumes, verifies numeric version ordering, and exercises a failed write followed by a successful retry.

Existing or intended home: `scripts/build-base-component.sh`. Tier: runtime.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-base-component-dev-mavergreen-base:4 (3040–3045)

Binding: Finding: base-no-downgrade: stage .base/version, install helper/paths only if missing/malformed/older numeric installed version, clean stage either way; revisit Installer shared component order/refusal.

> **The base never downgrades.** Its payload is only staged, under `.base/<version>/`; its postinstall
> installs the helper and the `paths.d`/`manpaths.d` entries only over a missing helper, a missing or malformed
> `installed-version`, or an older one, compared numerically (`1.0.10` is newer than `1.0.9`), and
> removes the staged copy either way. An old product installer run on a box with a newer helper keeps
> the newer helper. Reconsider if Installer turns out to refuse or mis-order a shared component across
> product archives.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
