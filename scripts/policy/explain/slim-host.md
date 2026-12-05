# slim-host

State: implemented in the installed helper. The selected host
architecture controls the default. The installed operation reports
status, persists on or off, and applies declared component globs.
Turning slimming off identifies products to reinstall for their full
slices. Product staging and final conformance both validate the globs.
Generated postinstall scripts request slimming only on the boot volume.

Implementation: `scripts/mavergreen.sh`, `scripts/render-manifest.sh`,
and `scripts/check-artifact-conformance.sh`. Tier: installed helper operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-toolchain-one-product-default-target-10-9-x86-64:9 (340–345)

Binding: Finding:  slim-host: boot-volume postinstall nonfatal, x86 default on/Apple Silicon off, durable on/off/status; off does not restore, reinstall required, delete thin arm64-only host payload on x86.

> **Slimming thins only a product's host payload.** `mavergreen slim apply <product>`, run by every
> postinstall on the boot volume and never fatally, strips the other host arch's slice from the programs
> that run on this Mac and the libraries they load. It is on by default on an x86_64 Mac and off on
> Apple Silicon; `mavergreen slim on|off|status` sets and shows it, and the setting survives updates.
> `slim off` restores nothing: reinstall a slimmed product to get its other slices back. On an x86_64
> Mac a thin arm64-only Mach-O file in the host payload is deleted outright, not thinned.

### the-toolchain-one-product-default-target-10-9-x86-64:10 (347–350)

Binding: Finding:  slim-host: repeatable declared globs only, none means no slimming; component-wise * and ? never slash and no **.

> - **A product declares its host payload** with `stage_product.sh --slim-host GLOB` (repeatable;
>   manifest array `slim-host`), and slim touches only files matching those globs. A product with none
>   is never slimmed. A glob matches one path component at a time, as many components as it has: `*`
>   and `?` never match `/`, and there is no `**`.

### the-toolchain-one-product-default-target-10-9-x86-64:13 (357–358)

Binding: Finding:  slim-host: fail fat host Mach-O in bin/libexec without declared globs, deviation may excuse.

> - **Conformance check `slim-host`** fails a product with fat Mach-O under `bin/` or `libexec/` that
>   declares no `slim-host`; a deviation can excuse it.

### the-helper-mavergreen:12 (2977–2977)

Binding: Finding:  slim-host: status/on/off Mac only, x86 default on and Apple Silicon off, on slims installed products now, off restores nothing and names products needing reinstall.

> | `slim status\|on\|off` | shows or sets whether installed products are thinned to this Mac's arch (default on for an x86_64 Mac, off on Apple Silicon); `on` slims every installed product now; `off` restores nothing and names the products to reinstall. A Mac only |

### the-helper-mavergreen:13 (2978–2978)

Binding: Finding:  slim-host: slim apply product thins declared host globs, every postinstall calls it.

> | `slim apply <product>` | thins that product's `slim-host` files now (see "The toolchain: one product, default target 10.9 x86_64"); every postinstall calls it |

### stage-product-sh-the-one-way-to-get-install-scripts:4 (3072–3075)

Binding: Finding: install-order/install-hook-status/slim-host: postinstall link fatal, boot-only slim nonfatal warning, registry-derived agent load then product hook.

> - **postinstall**: `mavergreen link <product>`, failing the install if it fails; then, on the boot
>   volume only, `mavergreen slim apply <product>`, whose failure prints `<product>: could not slim; the
>   universal tree stays` and never fails the install; then the updater's agent load (`--updater-app`,
>   whose place and label come from the registry); then the `--postinstall-hook`.

### where-a-product-may-install:16 (3178–3178)

Binding: Finding: slim-host: fat bin/libexec host Mach-O needs slim globs; exception pkg filename.

> | `slim-host` | a product with fat Mach-O under `bin/` or `libexec/` declares `slim-host` globs (see "The toolchain: one product, default target 10.9 x86_64") | the pkg filename |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
