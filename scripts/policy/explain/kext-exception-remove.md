# kext-exception-remove

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/kext_sig_exception.sh`. Tier: runtime.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### kexts-that-load-at-boot:3 (3128–3130)

Binding: Finding: kext-exception-exact/kext-exception-remove/kext-no-bespoke-edit: add only declared IDs at installed CFBundleVersion, remove on uninstall, never alter unrelated Apple keys or hand-edit.

> The doctrine: **add exactly the declared bundle ids and nothing else, each at the installed kext's
> own `CFBundleVersion`; remove them at uninstall; never touch any other key of Apple's file.** The
> facility does all three; no product edits the file itself.

### kexts-that-load-at-boot:5 (3136–3141)

Binding: Finding: kext-exception-remove/uninstall-hook: stage shared exception helper and generated pre-uninstall; prior product hook preserved as pre-uninstall.product and runs first, failure stops.

> - the product's tree gets `libexec/mavergreen/kext-sig-exception` (shipyard's
>   `scripts/kext_sig_exception.sh`, `add PLIST ID VERSION` / `remove PLIST ID`, which changes only that
>   `<key>`/`<string>` pair and refuses a binary plist or one with no list) and a generated
>   `libexec/mavergreen/pre-uninstall` that removes each id from the target volume's list, so
>   uninstall needs no shipyard. A `pre-uninstall` the product staged itself is kept as
>   `pre-uninstall.product` and runs first; its failure stops the uninstall, as before.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
