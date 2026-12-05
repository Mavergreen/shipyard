# kext-exception-exact

State: implemented through product staging and final conformance.
The checker compares the generated exception set to the actual installed
bundle identifiers in the package. It refuses duplicate, ambiguous,
unknown, or dependency-only entries. The generated script obtains the
version from the installed bundle.

Implementation: `scripts/stage_product.sh`, `scripts/kext-facts.sh`, and
`scripts/check-artifact-conformance.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### kexts-that-load-at-boot:2 (3122–3126)

Binding: Finding: kext-exception-exact/kext-restart-after-write: unsigned 10.9 kext requires declared exception in Apple list absent kext-dev-mode; restart kextd after list changes.

> **A family kext is unsigned, so stock 10.9 loads it only by exception.** Without
> `kext-dev-mode=1`, kextd refuses an unsigned kext in `/Library/Extensions` ("invalid signature for
> <id>, will not load") unless its bundle id is a key of `OSKextSigExceptionList` in
> `/System/Library/Extensions/AppleKextExcludeList.kext/Contents/Info.plist` (Wowfunhappy's mechanism,
> proven in Recaulk). kextd reads that list once, so it is restarted after the list changes.

### kexts-that-load-at-boot:3 (3128–3130)

Binding: Finding: kext-exception-exact/kext-exception-remove/kext-no-bespoke-edit: add only declared IDs at installed CFBundleVersion, remove on uninstall, never alter unrelated Apple keys or hand-edit.

> The doctrine: **add exactly the declared bundle ids and nothing else, each at the installed kext's
> own `CFBundleVersion`; remove them at uninstall; never touch any other key of Apple's file.** The
> facility does all three; no product edits the file itself.

### kexts-that-load-at-boot:4 (3132–3134)

Binding: Finding: kext-exception-exact: repeatable --boot-kext ID must match exactly one staged kext, XML plist and top-level first CFBundleVersion.

> `stage_product.sh --boot-kext <bundle id>` (repeatable) names a kext staged anywhere under the stage;
> staging refuses an id no staged kext carries, an id two kexts carry, and a kext whose `Info.plist`
> is not XML or whose first `CFBundleVersion` is not its top-level one. Then:

### kexts-that-load-at-boot:7 (3149–3153)

Binding: Finding: kext-exception-exact/kext-no-bespoke-edit: boot-loading Library/Extensions kext listed or scoped ID deviation, dependency-only kext excluded; reject nonexistent listed IDs and bespoke Apple plist edits without exception.

> Conformance enforces it from the pkg: a kext directly in `Library/Extensions` that loads other than
> as a dependency (a library kext declares `OSBundleCompatibleVersion` and no `IOKitPersonalities`)
> is listed through `--boot-kext` or declared `- kext-sig-exception:<id>: <reason>`; an id listed for a
> kext the pkg does not ship fails; and a pre- or postinstall that names `AppleKextExcludeList` or
> `OSKextSigExceptionList` outside the generated block fails, with no deviation.

### kexts-that-load-at-boot:8 (3155–3157)

Binding: Finding: kext-exception-exact: revisit Apple list replacement/reshape or requirement broader than product IDs.

> Revisit if an Apple update on 10.9 replaces or reshapes the exclude list (the tool then refuses and
> installs fall back to `kext-dev-mode=1`), or a product needs a broader change to that file than its
> own ids.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
