# system-restore-no-clobber

State: implemented in the installed helper. Restoration confines all
destination parents to the selected volume, preserves foreign files, and
retains state if any path cannot be restored. The helper remembers already
restored originals so a retry can complete after a partial restoration.
The helper's check command reports replacement drift.

Implementation: `scripts/mavergreen.sh`. Tier: installed helper operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### install-layout-and-identity:3 (2836–2851)

Binding: Finding: EXAMPLE directory layout carries independent obligations: helper only family file /usr/local/bin, paths.d/manpaths.d, helper-owned farm, per-product manifest/tree and surviving state, selection/system-replace/base state; map product-single-prefix/link-farm/manifest/system-restore-no-clobber/base separately, not generic duplicate.

> ```
> /usr/local/bin/mavergreen                  the helper; the only family file in /usr/local/bin
> /etc/paths.d/mavergreen                    /usr/local/mavergreen/bin and /usr/local/mavergreen/sbin
> /etc/manpaths.d/mavergreen                 /usr/local/mavergreen/share/man
>
> /usr/local/mavergreen/
>   bin/  sbin/  share/man/man*/             link farm; written only by the helper
>   <product>/                               owned by one pkg; its preinstall removes it on every upgrade
>     mavergreen.plist                       the manifest
>     bin/ sbin/ lib/ libexec/ share/ etc/   the product's own layout
>   var/<product>/                           state that survives an upgrade; uninstall removes it
>   var/mavergreen/selections/<group>        which member owns the group's bare names
>   var/system-replace/<product>/            system files saved by system-replace, and its marker
>   .base/<version>/                         the staged helper, removed by the base postinstall
>   .base/installed-version                  the helper version last installed
> ```

### the-helper-mavergreen:11 (2976–2976)

Binding: Finding:  system-replace-target/system-restore-no-clobber: command behavior specified below, row points to that section.

> | `system-replace <product>` / `system-restore <product>` | below |

### system-replacement-10-9-only:6 (3016–3018)

Binding: Finding: system-restore-no-clobber: restore originals only over own links, report and retain saved originals for drift, clear state only after all restored; helper check reports drift.

> - **`system-restore` puts back what was saved**, and never clobbers: a path that is no longer our link
>   is reported and its saved original kept. The saved state is cleared only when everything came
>   back. `check` reports any replacement that has drifted.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
