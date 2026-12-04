# uninstall-hook

State: implemented in the installed helper. After checking dependents, it
runs the executable pre-uninstall hook with its own interpreter, the
selected root and product, and inherited streams. Unsafe hook paths,
failures, and cancellation stop uninstall before restoration or removal.

Implementation: `scripts/mavergreen.sh`. Tier: installed helper operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### install-layout-and-identity:6 (2865–2878)

Binding: Finding:  uninstall-hook/helper-root-safe: fixed non-symlink pre-uninstall path runs by shebang before restore/unlink/removal for every root, passes root/product env and stdio; nonzero aborts naming status, SIGINT is reported cancelled, hook itself handles nonboot root and no-op success, host header required.

> **A product's pre-uninstall hook** is a fixed path in its tree,
> `<product>/libexec/mavergreen/pre-uninstall` — no manifest key, and never a symlink (the helper
> refuses one outright, unread: the payload is ours, so a hook is never legitimately a link).
> `mavergreen uninstall <product>` runs it, by its own shebang, before system-restore, unlink or any
> removal, with `MAVERGREEN_ROOT` set to the helper's root (`/` by default) and `MAVERGREEN_PRODUCT`
> set to the product; stdin, stdout and stderr are inherited, so it may prompt. Exit 0 lets the
> uninstall proceed; anything else stops it before anything is removed, naming the hook's path and
> its exit status. A real Ctrl-C at that prompt delivers `SIGINT` to the hook and the helper together
> (they share the terminal's process group); the helper ignores its own copy while the hook runs, so
> it survives to see the hook's signal-killed exit status (above 128) and reports the uninstall as
> cancelled rather than failed. The hook decides what applies to that root — the helper never skips
> it for a non-`/` root — so work that only makes sense on the running system starts
> `[ "${MAVERGREEN_ROOT:-/}" = / ] || exit 0`. Like any tracked script it is host-declared on line 2,
> and it exits 0 when it has nothing to do.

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

### kexts-that-load-at-boot:5 (3136–3141)

Binding: Finding: kext-exception-remove/uninstall-hook: stage shared exception helper and generated pre-uninstall; prior product hook preserved as pre-uninstall.product and runs first, failure stops.

> - the product's tree gets `libexec/mavergreen/kext-sig-exception` (shipyard's
>   `scripts/kext_sig_exception.sh`, `add PLIST ID VERSION` / `remove PLIST ID`, which changes only that
>   `<key>`/`<string>` pair and refuses a binary plist or one with no list) and a generated
>   `libexec/mavergreen/pre-uninstall` that removes each id from the target volume's list, so
>   uninstall needs no shipyard. A `pre-uninstall` the product staged itself is kept as
>   `pre-uninstall.product` and runs first; its failure stops the uninstall, as before.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
