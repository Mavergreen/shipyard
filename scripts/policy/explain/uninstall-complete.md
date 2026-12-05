# uninstall-complete

State: implemented for verification of a staged alternate-volume filesystem
after uninstall. Live boot-volume launchd and Installer receipt effects still
need target evidence.

Implementation: `scripts/policy/verify-uninstall-final-state.sh`. Tier: runtime.

Run `sh scripts/policy/verify-uninstall-final-state.sh PRODUCT BEFORE_ROOT EXPECTED_ROOT AFTER_ROOT PRE_MANIFEST_SHA256 NEW_REPORT`
with three separate staged roots. Save the installed volume and manifest digest
before invoking the helper. Use the reviewed cleanup state as the expected
root. The verifier binds the selected product to its pre-uninstall manifest.
It compares all retained regular-file bytes and modes, symlink targets, and
bundle directory paths, including empty bundles. It also checks the absence
of the product tree, private state directory, and slimming marker. The report
contains the three tree and bundle inventory digests and carries no execution
authority.

The Shipyard fixture stages its packaged base and product components, runs
the staged `mavergreen --root` helper, and checks the resulting tree against
an independently staged base-only volume. It catches changed preserved
contents and an empty leftover updater app. The fixture also checks the
manifest digest and the boot-volume refusal. Its receipt and service commands
are local stubs.

On the boot volume, the helper retains the selected launchctl context and
checks a readable launchd listing for the plist's exact label after requesting
unload. It reports a still-registered job or an unavailable listing and
continues the remaining cleanup. A successful list with the label absent
also covers jobs that were already unloaded. The test exercises these
outcomes with isolated commands. A live boot-volume unload still needs
target evidence.

The alternate-volume fixture exercises the public uninstall operation with
both plist readers. Cleanup distinguishes missing or empty path arrays from
malformed arrays, reports entries that are not strings, and continues to the
later valid entries. The helper preserves exact string paths and completes
later product, state, and receipt operations after an earlier list error. The
fixture replaces the receipt command with a volume-scoped local stub.
An unavailable or invalid package identifier fails receipt cleanup when the
receipt tool is present. A malformed group fails reselection without reading
or changing that selection. Other removals and valid receipt operations still
run. The alternate-volume fixture also refuses any host service invocation.

The Mavericks launchctl can log a per-job removal error while returning
success from the enclosing command. [Apple's launchctl source for Mavericks](https://raw.githubusercontent.com/apple-oss-distributions/launchd/launchd-842.92.1/support/launchctl.c)

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### groups-lines-and-selection:5 (2949–2952)

Binding: Finding:  selection-explicit/uninstall-complete: select explicitly moves; uninstall selected selects sole remaining member else clears, link may fill missing selection.

> - **`select` moves it.** Besides `select`, and a `link` into a group with no selection or whose
>   selected member is gone, **only `uninstall` changes a selection**: uninstalling the selected
>   member selects the one member left, if exactly one is, and otherwise clears the selection for the
>   user to choose.

### the-helper-mavergreen:10 (2975–2975)

Binding: Finding:  uninstall-complete: uninstall behavior specified below, row is contextual pointer rather than unrelated duplicate.

> | `uninstall <product>` | below |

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

### the-base-component-dev-mavergreen-base:3 (3032–3038)

Binding: Over4GiB uses ordered disjoint product components after base; first owns ID/manifest/scripts, later part-N from2 is script-free/unregistered; uninstall forgets receipts. Revisit demonstrated10.9 support for larger single component. Old base-no-downgrade unit remains unchanged at new:4.

> **A product over 4 GiB ships as several components in one archive**, since a component's BOM records
> its total size in 32 bits. `set_install_floor.sh` takes `--component` once per component, in order,
> after the base. The first carries the product identifier, `mavergreen.plist` and the scripts; each
> further one is a part, `<identifier>.part-<N>` from N = 2, script-free, with a payload disjoint
> from the others and unregistered with the helper. `mavergreen uninstall` forgets the parts'
> receipts with the product's.
> Revisit trigger: 10.9's installer is shown to accept a component over 4 GiB.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
