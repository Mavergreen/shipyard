# install-root-safe

State: implemented by the generated scripts from `scripts/stage_product.sh`.
Tier: operation.

The generated preinstall and postinstall validate the supplied Installer
volume before invoking helpers or hooks. A missing volume leaves preinstall
with no work and fails postinstall. Alternate volumes cannot resolve to the
boot root, and helper, product directory, and requirement paths are checked
on the selected volume. Preinstall validates requirements before unlinking,
relinks the outgoing version when its hook fails, and restricts cleanup to
that product tree and valid prior bundle entries. Postinstall leaves installed
payload in place when its hook fails. Separate authored-hook checks own which
commands custom hooks may run against the boot volume.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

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

### stage-product-sh-the-one-way-to-get-install-scripts:7 (3101–3118)

Binding: Finding: install-root-safe/install-hook-status/stage-product-only: scripts require Installer target, product hooks only and running-system operations boot-only; validate sh syntax, subshell last status, pre failure stops before removal/relinks outgoing helper with remedy, post failure leaves installed state, explicitly aggregate essential errors; avoid exit/set -e and final guard &&.

> Both anchor on Installer's target volume and never on `/`: with none, the preinstall removes nothing
> and the postinstall fails. **A product's own steps go in the hooks**, appended to the generated
> scripts, never in a hand-written script: that is what keeps unlink-remove-link the same in every
> product, and check 23 enforces the call. Hooks see the volume as `$ROOT` (empty for the boot
> volume), and **a hook touches the running system (`launchctl`, `kextload`, `open`, …) only inside
> `if [ -z "$ROOT" ]; then … fi`**: an install to another volume must not load that volume's jobs or
> kexts into the system doing the installing. The updater's agent load follows the same rule. **Each
> hook runs in a subshell, and its last command's status is its verdict.** `stage_product.sh` refuses
> to stage a hook that `sh -n` rejects. A failing preinstall hook stops the install before the tree is
> removed, which is how a preset refuses a missing dependency. When a helper is installed, the
> outgoing version is relinked; if that relink fails, the preinstall says so and names
> `mavergreen link <product>` as the remedy. A failing postinstall hook fails the install, but
> Installer does not roll back: the product stays installed and linked, and whatever the hook did
> before it failed stays done. So a best-effort step ends `|| true`, and an essential one records its
> failure: the hook starts `_rc=0`, the step ends `|| _rc=1`, and the hook ends `[ "$_rc" -eq 0 ]`. A
> guard is written as `if [ -z "$ROOT" ]; then …; fi`, never as `[ -z "$ROOT" ] && …` on the last line
> (that line is false on another volume). A hook contains no `exit` and no `set -e`: the subshell sits
> left of `||`, so `set -e` inside it is silently ignored, not enforced.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
