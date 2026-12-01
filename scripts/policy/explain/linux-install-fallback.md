# linux-install-fallback

State: planned; no executable enforcement is claimed.

Contract: Without root, working sudo -n or writable /usr/local/mavergreen, install the prefix under ~/.local/mavergreen/shipyard and report that choice on stderr. Revisit when the cmake product has Linux binaries or a family build needs a prerequisite absent from the shared list.

Intended home: `scripts/stage-shipyard-prefix.sh`.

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
