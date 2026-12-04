# uninstall-restore-first

State: implemented in the installed helper. After a successful pre-uninstall
hook, it restores replaced system paths before removing product state.
If restoration fails, the installed manifest and removal targets stay
available for retry.

Implementation: `scripts/mavergreen.sh`. Tier: installed helper operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-helper-mavergreen:15 (2981–2997)

Binding: Finding: uninstall-dependents/uninstall-hook/uninstall-restore-first/uninstall-complete/helper-root-safe: refuse dependent tree symlinks even dangling, list remedies; own links exempt; validate hook parent/root, executable and no symlink, propagate/cancel status; restore before any removal and stop on failure; validate outside/generated paths and parent containment, unload boot-volume jobs, remove product/state, reselect/forget; after restore best-effort all actions then fail on any error.

> **`uninstall`** first refuses, exit 1 and nothing removed, while another installed product's tree (a directory under the prefix holding a `mavergreen.plist`) holds a symlink that resolves into this product's tree, relative or absolute and even if its target is missing; it prints why, then one `sudo mavergreen uninstall <dependent>` line per dependent product. Links inside the product's own tree never count. Then it runs the tree's `libexec/mavergreen/pre-uninstall` hook, if there is one, by its
> own shebang, with `MAVERGREEN_ROOT`/`MAVERGREEN_PRODUCT` set and stdin/stdout/stderr inherited; a
> hook that is a symlink, that exists but is not executable, that exits non-zero, or whose parent path
> resolves outside the target volume stops uninstall before anything is removed, naming the hook's
> path and its exit status (a status above 128 -- including one from a real Ctrl-C at the hook's own
> prompt, which the helper survives on purpose -- is reported as cancelled, not failed). Then it runs
> `system-restore` if the product
> has replaced system files, and **stops there if that fails**, removing nothing: the manifest
> survives, so a retry can finish the restore. Then it unlinks; removes each `outside` and `generated` entry (a `generated` entry that does not exist is not an error) — a file or link, or a whole bundle directory (`.app`,
> `.kext`, `.prefPane`, `.plugin`, `.bundle`, `.framework`, `.jdk`), unloading a launchd job first when the
> root is `/`; never a
> plain directory, and never an entry that is empty, absolute, ends in `/`, has an empty, `.` or `..` segment or lies under
> `usr/local/mavergreen/`; removes the tree and `var/<product>`; never removes an entry, the tree
> or `var/<product>` when its parent directory resolves (through symlinks) outside the target volume; re-selects (above); and forgets the
> receipt. Past the restore it is **best-effort-then-fail**: every step runs, each failure is reported,
> and it exits non-zero at the end — neither a silent success nor a half-uninstall that stopped at
> the first error.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
