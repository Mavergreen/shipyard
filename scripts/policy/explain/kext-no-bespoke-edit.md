# kext-no-bespoke-edit

State: implemented artifact conformance check.

The gate reads the preinstall and postinstall files that each component's
`PackageInfo` selects. The permitted postinstall
block must match the staging renderer byte for byte, refer to the actual packaged
kexts, and ship the shared exception helper. A reference to either Apple list name
elsewhere in an installer script, an incomplete block, or a modified helper fails
conformance. The artifact report records a verdict when it reads installer scripts.

Home: `scripts/kext-facts.sh` and `scripts/check-artifact-conformance.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### kexts-that-load-at-boot:3 (3128–3130)

Binding: Finding: kext-exception-exact/kext-exception-remove/kext-no-bespoke-edit: add only declared IDs at installed CFBundleVersion, remove on uninstall, never alter unrelated Apple keys or hand-edit.

> The doctrine: **add exactly the declared bundle ids and nothing else, each at the installed kext's
> own `CFBundleVersion`; remove them at uninstall; never touch any other key of Apple's file.** The
> facility does all three; no product edits the file itself.

### kexts-that-load-at-boot:7 (3149–3153)

Binding: Finding: kext-exception-exact/kext-no-bespoke-edit: boot-loading Library/Extensions kext listed or scoped ID deviation, dependency-only kext excluded; reject nonexistent listed IDs and bespoke Apple plist edits without exception.

> Conformance enforces it from the pkg: a kext directly in `Library/Extensions` that loads other than
> as a dependency (a library kext declares `OSBundleCompatibleVersion` and no `IOKitPersonalities`)
> is listed through `--boot-kext` or declared `- kext-sig-exception:<id>: <reason>`; an id listed for a
> kext the pkg does not ship fails; and a pre- or postinstall that names `AppleKextExcludeList` or
> `OSKextSigExceptionList` outside the generated block fails, with no deviation.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
