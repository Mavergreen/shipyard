# tool-prerequisites

State: implemented by the shared install action and Linux prerequisite operation.

The inventory reports all missing tools in a single result. Check mode leaves
package and privilege tools untouched. Provision mode uses the documented
package manager only with an available execution path and then reruns the
inventory. The separate install-action fixture proves PyYAML is imported into
the job's existing Python interpreter.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:5 (87–100)

Binding: Prerequisites/failures belong to the shared action; package/tree parity excludes updater; PATH and environment point into that prefix; shared compiler defaults forbid bespoke flags or recursion; fallback and revisit triggers are scoped.

>   On Linux install@v1 first checks every tool shipyard and a build need
>   (`linux-prerequisites.sh`: cmake, make, curl, git, tar, gzip, cpio, xz, python3 with PyYAML, CA
>   certificates), installing the missing ones with apt as root or under `sudo -n`, else failing once
>   naming them all. So no product keeps an apt list for shipyard. It then lays down the pkg's own
>   `/usr/local/mavergreen/shipyard` from the ref you pinned, staged as the pkg is
>   (`stage-shipyard-prefix.sh`, `package-pkg.sh --tree-only`; a test holds the trees equal, less the
>   updater), links the launchers into `/usr/local/mavergreen/bin` on `PATH`, and points
>   `SHIPYARD_SCRIPTS` and `MavericksShipyard_DIR` into it. There the launchers run the host's
>   `cmake` (a consumer's stand-in `cmake` must not exec `shipyard-cmake`: the launcher refuses the
>   loop), and the toolchain file gives every compiler not named the pinned clang22 with its
>   `ld64.lld`. Never hand-roll `-DCMAKE_TOOLCHAIN_FILE`/`-DCMAKE_C_COMPILER` on Linux. Without root,
>   `sudo -n` or a writable `/usr/local/mavergreen`, the prefix is `~/.local/mavergreen/shipyard`, said
>   on stderr. Revisit when the cmake product ships a Linux build, or a family Linux build needs a
>   tool the list lacks (add it there, not to the product).

### shipyard-consume-its-facilities-never-hand-roll-them:8 (123–127)

Binding: Make PyYAML importable in the existing job Python only when missing, without interpreter swap. Consumers neither provision it themselves nor skip the release conventions gate.

>   On every runner it also makes **PyYAML** importable for the job's own `python3` (`pip --user`,
>   only when missing; it never swaps in another interpreter). The conventions gate needs it to parse
>   workflows, and a product repo's suite runs that gate in its release job. So a repo neither
>   provisions PyYAML itself nor skips the gate for want of it: both were tried (drydock and pi
>   provisioned their own, fd and rg skipped), and a skipped gate checks nothing.
