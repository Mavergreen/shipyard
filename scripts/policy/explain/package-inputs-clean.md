# package-inputs-clean

State: implemented at package input and fetch boundaries.

The shared original-tree validator refuses AppleDouble before staging or reusing
a previously extracted destination. The standalone archive and component payload
readers also refuse AppleDouble members before extraction. The fixtures exercise
originals, archive entries, fresh component payloads, and cached destinations.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### standalone-archive:11 (2771–2773)

Binding: Finding:  package-inputs-clean: refuse rather than strip AppleDouble in staged tree/apps, archive and pkg payload, report first finding.

> - **AppleDouble files are refused, never stripped.** `stage_standalone.sh` fails on a `._*` file in the
>   tree or a staged app, `check-standalone-archive.sh` on a `._*` entry, and `fetch_product_pkg.sh` on a
>   pkg whose Payload holds one, each naming the first.
