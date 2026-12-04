# base-first

State: implemented by the archive writer and native distribution reader. The portable base fixture builds real packages, reads their component order, and verifies that the product cannot use the reserved base component identifier.

Existing or intended home: `scripts/build-base-component.sh`. Tier: runtime.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-base-component-dev-mavergreen-base:2 (3022–3030)

Binding: Finding: base-first/install-order: each product archive includes shipyard-versioned base first, reject product using base ID; base postinstall installs helper before product postinstall, preinstall only uses existing helper, product postinstall can fall back to newest staged helper.

> **Every product archive carries the helper, as the component `dev.mavergreen.base`, listed first**,
> so any single product installs on a clean box. `set_install_floor.sh` adds it — built by
> `build-base-component.sh` from the packaging shipyard's own copy of the helper, and versioned with
> that shipyard — checks that it came out first, and refuses `--identifier dev.mavergreen.base` for the
> product itself. First, for its postinstall: Installer lays down every payload before running any
> postinstall, then runs the postinstalls in Distribution order, so a base listed first has installed
> or upgraded `/usr/local/bin/mavergreen` before the product's postinstall runs it (a product's
> *preinstall* runs before the base's payload lands, so it uses the helper only if one is already
> installed). The product postinstall also falls back to the newest helper staged under `.base/`.

### the-base-component-dev-mavergreen-base:3 (3032–3038)

Binding: Over4GiB uses ordered disjoint product components after base; first owns ID/manifest/scripts, later part-N from2 is script-free/unregistered; uninstall forgets receipts. Revisit demonstrated10.9 support for larger single component. Old base-no-downgrade unit remains unchanged at new:4.

> **A product over 4 GiB ships as several components in one archive**, since a component's BOM records
> its total size in 32 bits. `set_install_floor.sh` takes `--component` once per component, in order,
> after the base. The first carries the product identifier, `mavergreen.plist` and the scripts; each
> further one is a part, `<identifier>.part-<N>` from N = 2, script-free, with a payload disjoint
> from the others and unregistered with the helper. `mavergreen uninstall` forgets the parts'
> receipts with the product's.
> Revisit trigger: 10.9's installer is shown to accept a component over 4 GiB.

### new-project-checklist:24 (3914–3918)

Binding: Finding:  registry-member/product-single-prefix/stage-product-only/base-first: register product first, stage own tree and hooks via shared helper, product archive includes base via set_install_floor.

> 14. If it ships a `.pkg`: register its short name, pkg identifier and repo in shipyard's
>     `scripts/product-names` first; stage
>     everything under `usr/local/mavergreen/<short name>/`; get the install scripts and manifest from
>     `stage_product.sh` (product-specific steps as hooks); wrap with `set_install_floor.sh`, which
>     adds `dev.mavergreen.base`. See "Install layout and identity".

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
