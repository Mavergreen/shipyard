# install-requires

State: implemented by the native staging operation and the generated
preinstall. It verifies every required product and minimum version before
unlinking any product, and names each unmet dependency. The generated manifest
also records the validated requirements in order for the installed helper.
The source excerpt below predates that manifest field. Bundled inputs are
measured separately by the archive staging contract.

Existing or intended home: `scripts/stage_product.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### standalone-archive:5 (2734–2736)

Binding: Finding:  bundled-requires/install-requires: every bundled short is declared requirement, same requires given to derivation and stage_product.

> 2. **Keep `requires`.** Every bundled SHORT must be one of the product's `requires`, since the pkg
>    installs that product instead of carrying it; the same `--requires` go to the derivation and to
>    `stage_product.sh`.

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

### stage-product-sh-the-one-way-to-get-install-scripts:5 (3077–3087)

Binding: Finding: install-requires/requires-on-host: require distinct registered nonself product, reject invalid/unorderable minimum at staging, shared comparator; stage-only requirements not manifest; host-specific requirements and slim globs have separate rules.

> `--requires` replaces a hand-written "is product X installed?" or "is it new enough?" check in a
> preinstall hook: 1password once checked for Porthole and Container Tools, signal-desktop only for
> Porthole, and Porthole for nothing, and the three drifted. Each `--requires <short>` must name a
> different, registered product (`scripts/product-names`); an unregistered or self-naming
> `--requires` fails staging (exit 2). A minimum (`--requires container-tools>=20261019.1`) is
> compared by `scripts/lib/vercmp.sh`, the family's one comparator, which the preinstall carries
> inline; a minimum it cannot order (empty, `1.0-rc1`, `abc`) fails staging (exit 2). It does no
> old-layout detection, and is stage_product-only: it never reaches `render-manifest.sh` or the
> manifest. `--requires-on-host ARCH:SHORT[>=VERSION]` is the same requirement for one host arch, and
> `--slim-host GLOB` names the host payload slim may thin; both are in "The toolchain: one product,
> default target 10.9 x86_64".

### stage-product-sh-the-one-way-to-get-install-scripts:6 (3089–3099)

Binding: Require shared sdk10-9 without a version floor; every Longboat supporting that short writes SDKSettings.json. Retire the old20261024.3 floor/reinstall remedy; preserve relative links, sdk109/sdk113 transition, pinned CI-only Longboat guest setup and dependent uninstall refusal.

> Require what you use, at the version that has it. The 10.9 SDK is installed once, by
> `sudo longboat sdk install 10.9`, as the product `sdk10-9`, and each toolchain's `SDKs` links to
> `../sdk10-9/SDKs` instead of shipping a copy. So clang-22's toolchains require `sdk10-9`, with no floor: every
> Longboat that installs `sdk10-9` (20261129.1 on) writes its `SDKSettings.json`. The old
> `sdk109` and `sdk113` stay installable and uninstallable, and an installed toolchain's `../sdk109/SDKs`
> still resolves, until every released toolchain requires `sdk10-9`. A `--requires`
> binds every repo whose CI installs that pkg, too: a 10.9 test that installs a toolchain first
> installs Longboat's pinned release and runs that command, as clang-22's and swift's
> `on-mavericks` jobs do. Pin it as clang-22 does: a `components/longboat/version` labelled CI only
> in `INGREDIENTS.md`, released by nothing. Longboat refuses to uninstall `sdk10-9` while a toolchain
> links into it.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
