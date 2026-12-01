# slim-marker-order

State: planned; no executable enforcement is claimed.

Contract: Record slim state before mutating payload. Automatic slimming is boot-volume only; explicit --root uses running-Mac architecture. Preserve signed bundles, hardlinks, archives and non-Mach-O files.

Intended home: `scripts/mavergreen.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-toolchain-one-product-default-target-10-9-x86-64:12 (348–351)

Binding: Finding:  slim-exclusions: exclude signed bundle files, hardlinks, archives, non-Mach-O; NEW slim-marker-order: marker precedes mutation; automatic boot-only, explicit --root uses running Mac arch.

> - **Slim never touches** a file inside a signed bundle, a hard-linked file, an archive, or a non-Mach-O
>   file. It writes its marker, `var/mavergreen/slimmed/<product>`, before it changes anything. The postinstall
>   never slims a volume other than `/`. An explicit `mavergreen --root VOL slim apply` does, using the
>   running Mac's arch.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
