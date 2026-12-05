# install-hook-status

State: planned migration; this entry does not claim portable enforcement.

The native authored-hook checker in `scripts/policy/install-hook-status.sh`
refuses syntax errors, direct `exit` or `errexit`, and an unhandled final
ROOT guard. The focused fixture exercises both statuses without running
the input. Existing generated preinstall and postinstall fixtures prove
their own execution and failure handling. Adoption still needs to bind
authored and generated hook files to each package caller.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### stage-product-sh-the-one-way-to-get-install-scripts:4 (3072–3075)

Binding: Finding: install-order/install-hook-status/slim-host: postinstall link fatal, boot-only slim nonfatal warning, registry-derived agent load then product hook.

> - **postinstall**: `mavergreen link <product>`, failing the install if it fails; then, on the boot
>   volume only, `mavergreen slim apply <product>`, whose failure prints `<product>: could not slim; the
>   universal tree stays` and never fails the install; then the updater's agent load (`--updater-app`,
>   whose place and label come from the registry); then the `--postinstall-hook`.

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
