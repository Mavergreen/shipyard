# system-replace-target

State: implemented. A separate payload-free System Replace package invokes
the installed helper on the selected volume. The helper requires the
product to be installed there and reads that volume's macOS version before
accepting a replacement.

The helper reads `ProductVersion` from the selected target volume's
`SystemVersion.plist`. A Mavericks 10.9 target permits replacement after
the other checks pass. A different or unreadable target version stops the
operation before it replaces a file. The diagnostic names the observed
version when available.

Implementation: `scripts/mavergreen.sh`. Tier: installed helper operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-manifest-product-mavergreen-plist:13 (2928–2928)

Binding: Finding:  manifest-generated/system-replace-target: repeatable --replaces absolute system path to tree path.

> | `replaces` | `--replaces /abs/path=tree/path`, repeatable | system-replace, below |

### the-helper-mavergreen:11 (2976–2976)

Binding: Finding:  system-replace-target/system-restore-no-clobber: command behavior specified below, row points to that section.

> | `system-replace <product>` / `system-restore <product>` | below |

### system-replacement-10-9-only:2 (3001–3005)

Binding: Finding: system-replace-target: product declares absolute system to relative tree mapping, own pkg leaves system untouched; separate payload-free system-replace pkg invokes helper and requires installed product.

> A product that makes a sensible drop-in for a system tool declares it: `--replaces
> /usr/bin/ssh=bin/ssh` (openssh is the first). The product's own pkg never touches system files. A
> separate, payload-free **System Replace** pkg (`package-system-replace.sh`, identifier
> `<product identifier>.system-replace`) does, by running `mavergreen system-replace <product>`, and
> fails unless the product is installed.

### system-replacement-10-9-only:3 (3007–3009)

Historical source context for the current 10.9 limit.

Binding: Finding: system-replace-target: allow target volume 10.9 only, report modern volume refusal; reconsider non-system-volume modern use.

> - **10.9 only.** On modern macOS `/usr/bin` is on the sealed system volume, so the helper reads the
>   target volume's version and refuses, saying why. That is the OS forbidding it, not a parity
>   failure. Reconsider when a modern-macOS use appears that does not need to write the system volume.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
