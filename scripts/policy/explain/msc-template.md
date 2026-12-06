# msc-template

State: implemented checkout rule; adoption and prose retirement remain separate.

Runner: `scripts/policy/rules/templates.sh`. Canonical data: `scripts/templates/msc.sh`. Tier: checkout.

Tracked `build/msc.sh` and root `msc.sh` are compared byte for byte using frozen source. Scratch copies are not subjects. Missing authoritative data or unbound inputs block inspection; measured drift fails with the first native byte difference. Shared deviation declarations preserve their existing matcher semantics and produce `exempt-with-record` with the actual reason; each copy is evaluated separately. No candidate script is executed. This contract does not prove wrapper presence or discovery behavior; those retain their own obligations.

The canonical locator uses a valid `SHIPYARD_SCRIPTS` directory or discovers the
installed CMake package through `shipyard-cmake`. A developer can set
`SHIPYARD_SCRIPTS` to a sibling checkout's scripts directory. The qualifier
about CMake user registry and sibling fallback below quotes the earlier prose.
The current locator behavior is covered by `tests/msc-template-test.sh`.

The new-project scaffold writes `build/msc.sh` from this template.
The strict checkout and the ordinary conventions gate enforce the
tracked scaffold's owned files. A correct but untracked wrapper is
rejected because it would be absent from the CI checkout. Update
the shared template and regenerate or copy the owned file.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:17 (194–201)

Binding: Use exported SHIPYARD_SCRIPTS after install action; otherwise use byte-identical shared msc discovery with documented PATH/absolute fallback and coordinated dev-prefix behavior.

> - **After `install@v1`, use `$SHIPYARD_SCRIPTS`** — the action exports the installed scripts dir.
>   **Everywhere else, source `msc.sh`**: copy `$SHIPYARD_SCRIPTS/templates/msc.sh` to your repo's
>   `build/msc.sh` and `. build/msc.sh`. It honours `SHIPYARD_SCRIPTS` when CI has set it, and otherwise
>   asks `shipyard-cmake` (from `PATH`, else `/usr/local/mavergreen/bin/shipyard-cmake`, so a shell
>   that predates the install still works) where `find_package(MavericksShipyard)` lands — so a
>   `CMAKE_PREFIX_PATH` dev override moves the scripts together with the modules. The gate requires your copy to match the
>   template **byte for byte**: eleven hand-kept copies had already drifted into three variants. Change
>   it in shipyard, not in your repo.

### version-scaffolding-shared-wrapped:2 (1490–1493)

Binding: Finding: version-wrapper/msc-template: shared implementations, thin repo wrappers and product noun only local; RULING current byte-identical msc template and launcher discovery supersede stale CMake user registry discovery; current direct generator replaces old notes wrapper for new workflow callers only, wrapper retained for compatibility/tests. Adjudication: Use the current byte-identical msc launcher discovery, not the retired CMake user registry. Keep version wrappers; new workflow notes callers invoke the generator directly, retaining the old notes wrapper for compatibility only.

> - **`version.sh`, `lib.sh`, and `release-notes-file.sh` live in shipyard.** A repo carries only
>   thin wrappers: `build/msc.sh` locates the installed scripts (`$SHIPYARD_SCRIPTS` → CMake user package
>   registry → sibling checkout), and `build/version.sh` / `build/release-notes-file.sh` exec the shared
>   implementation. Only the product name passed to the notes builder is genuinely per-repo.

### family-conventions-checked-not-just-written-down:27 (3412–3412)

Binding: Finding:  msc-template: check17 committed build/msc.sh or root msc.sh byte-identical shared template; untracked scratch exempt, report first difference.

> | **17.** A repo's **committed** `build/msc.sh` (or `./msc.sh`) equals `$SHIPYARD_SCRIPTS/templates/msc.sh` **byte for byte** | It is the one piece each product carries in order to find shipyard. Eleven hand-kept copies had drifted into three variants, so "the incantation" meant three different things depending on which repo you opened. Tracked copies only — an untracked scratch copy in your worktree is not what the repo ships, and the failure shows the first differing line |

### new-project-checklist:16 (3874–3875)

Binding: Finding:  msc-template: commit byte-identical shared build/msc.sh and fix shared template rather than local copy.

> 11. Copy `$SHIPYARD_SCRIPTS/templates/msc.sh` to `build/msc.sh` and commit it — the gate checks it
>    **verbatim**, so never edit your copy; fix the template in shipyard instead.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
