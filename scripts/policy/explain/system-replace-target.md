# system-replace-target

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/package-system-replace.sh`. Tier: runtime.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-manifest-product-mavergreen-plist:13 (2903–2903)

Binding: Finding:  manifest-generated/system-replace-target: repeatable --replaces absolute system path to tree path.

> | `replaces` | `--replaces /abs/path=tree/path`, repeatable | system-replace, below |

### the-helper-mavergreen:11 (2951–2951)

Binding: Finding:  system-replace-target/system-restore-no-clobber: command behavior specified below, row points to that section.

> | `system-replace <product>` / `system-restore <product>` | below |

### system-replacement-10-9-only:2 (2976–2980)

Binding: Finding: system-replace-target: product declares absolute system to relative tree mapping, own pkg leaves system untouched; separate payload-free system-replace pkg invokes helper and requires installed product.

> A product that makes a sensible drop-in for a system tool declares it: `--replaces
> /usr/bin/ssh=bin/ssh` (openssh is the first). The product's own pkg never touches system files. A
> separate, payload-free **System Replace** pkg (`package-system-replace.sh`, identifier
> `<product identifier>.system-replace`) does, by running `mavergreen system-replace <product>`, and
> fails unless the product is installed.

### system-replacement-10-9-only:3 (2982–2984)

Binding: Finding: system-replace-target: allow target volume 10.9 only, report modern volume refusal; reconsider non-system-volume modern use.

> - **10.9 only.** On modern macOS `/usr/bin` is on the sealed system volume, so the helper reads the
>   target volume's version and refuses, saying why. That is the OS forbidding it, not a parity
>   failure. Reconsider when a modern-macOS use appears that does not need to write the system volume.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
