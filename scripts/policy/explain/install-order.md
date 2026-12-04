# install-order

State: implemented by the generated entry points in `scripts/stage_product.sh`.
The portable target fixture checks requirement failure before any side effect,
unlink before the preinstall hook, removal after that hook, preservation of
persisted state, link before the postinstall hook, and no slimming for a
secondary volume. The existing stage-product suites also exercise updater
loading, bundle cleanup, and boot-volume behavior.

Existing or intended home: `scripts/stage_product.sh`. Tier: operation.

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

### stage-product-sh-the-one-way-to-get-install-scripts:3 (3055–3071)

Binding: Finding: install-requires/install-order/install-root-safe: preinstall checks all registered requirements and minimum versions on target before any change, reports all; unlink existing helper, run outgoing-tree hook, remove valid prior outside bundles and own tree not var, skip unsafe/no-manifest entries, report cleanup failures nonfatal.

> - **preinstall**: first, for every `--requires <short>` (repeatable), refuses to proceed — before
>   `mavergreen unlink`, before anything else — if `usr/local/mavergreen/<short>/mavergreen.plist` is
>   missing on the target volume, naming this product's display name, `<short>`, and its releases URL
>   (from the registry) on stderr, and exits 1 having changed nothing. `--requires <short>>=<version>`
>   also refuses when that manifest's `version` is older than `<version>`, or is missing or
>   unorderable (`1.0-rc1`), naming the minimum and the installed version; every unmet requirement
>   is reported before it exits. Then `mavergreen unlink
>   <product>` if a helper exists; then the product's
>   `--preinstall-hook`, which still sees the outgoing version's tree and bundles; then removes each
>   bundle directory (`.app`, `.kext`, `.prefPane`, `.plugin`, `.bundle`, `.framework`, `.jdk`) that the
>   installed manifest lists in `outside`, so a file the new version drops (from Sparkle, say) cannot
>   linger inside a bundle and break its code-signature seal; then removes
>   `/usr/local/mavergreen/<product>` (never `var/`). Listed files are left for the payload to
>   overwrite, and an entry the helper's uninstall would refuse (absolute, `.`/`..`, in the tree, a
>   symlink, or under a parent that resolves off the volume) is left alone. With no readable manifest,
>   no bundle is removed. A bundle or tree it cannot remove is reported, never failing the install:
>   files the new version dropped may linger.

### stage-product-sh-the-one-way-to-get-install-scripts:4 (3072–3075)

Binding: Finding: install-order/install-hook-status/slim-host: postinstall link fatal, boot-only slim nonfatal warning, registry-derived agent load then product hook.

> - **postinstall**: `mavergreen link <product>`, failing the install if it fails; then, on the boot
>   volume only, `mavergreen slim apply <product>`, whose failure prints `<product>: could not slim; the
>   universal tree stays` and never fails the install; then the updater's agent load (`--updater-app`,
>   whose place and label come from the registry); then the `--postinstall-hook`.

### kexts-that-load-at-boot:6 (3142–3147)

Binding: Finding: kext-restart-after-write/install-order: after link before agent/hook update target volume list at installed version; restart kextd boot-only; report failure with fallback but install succeeds, absent list quietly skips.

> - the generated postinstall, right after `mavergreen link` and before the updater's agent and the
>   `--postinstall-hook`, lists each id at the installed kext's `CFBundleVersion` in the target
>   volume's list and, on the boot volume only, runs `launchctl stop com.apple.kextd` (launchd starts
>   it again). So a hook that loads the kext's LaunchDaemon runs after kextd has reread the list. A
>   failure is reported, naming `kext-dev-mode=1` as the fallback, and never fails the install; a
>   volume with no exclude list (not 10.9) is skipped quietly.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
