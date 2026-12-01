# base-first

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/build-base-component.sh`. Tier: runtime.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-base-component-dev-mavergreen-base:2 (2997–3005)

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

### new-project-checklist:24 (3853–3857)

Binding: Finding:  registry-member/product-single-prefix/stage-product-only/base-first: register product first, stage own tree and hooks via shared helper, product archive includes base via set_install_floor.

> 14. If it ships a `.pkg`: register its short name, pkg identifier and repo in shipyard's
>     `scripts/product-names` first; stage
>     everything under `usr/local/mavergreen/<short name>/`; get the install scripts and manifest from
>     `stage_product.sh` (product-specific steps as hooks); wrap with `set_install_floor.sh`, which
>     adds `dev.mavergreen.base`. See "Install layout and identity".

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
