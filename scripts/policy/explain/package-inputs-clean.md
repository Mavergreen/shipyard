# package-inputs-clean

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/stage-package-inputs.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### standalone-archive:11 (2771–2773)

Binding: Finding:  package-inputs-clean: refuse rather than strip AppleDouble in staged tree/apps, archive and pkg payload, report first finding.

> - **AppleDouble files are refused, never stripped.** `stage_standalone.sh` fails on a `._*` file in the
>   tree or a staged app, `check-standalone-archive.sh` on a `._*` entry, and `fetch_product_pkg.sh` on a
>   pkg whose Payload holds one, each naming the first.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
