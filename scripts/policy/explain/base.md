# base

State: implemented in the public artifact tier.

A package with a product manifest lists `dev.mavergreen.base` as the first component in its Distribution. Declare a reasoned exception against the package filename.

`shipyard-check --dist` reports this verdict from fresh package conformance.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### artifact-conformance-checked-at-package-time:10 (2595–2595)

Binding: Finding:  version-scheme/identifier/bundle-id/launchd-label/install-path/manifest/base/sdk-pin/cxxabi-single: enforce declared version shape, family identifiers/layout/base order, archive floor10.9.5, pinned per-slice SDK and single C++ runtime; split into atomic contracts.

> | Siblings | the version has the shape of the scheme `## Versioning` declares (`<upstream>-mavericks.N` with none; see "Versioning"); pkg identifier, top-level bundle identifiers and launchd Labels under `dev.mavergreen.*`; installed files only where the family installs, with a manifest and the base component first (see "Install layout and identity", below); a product archive declares the 10.9.5 floor; every shipped Mach-O slice records its arch's pinned SDK (see "SDK pinning"); no shipped Mach-O carries or loads a second C++ runtime (below) |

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

### where-a-product-may-install:10 (3172–3172)

Binding: Finding: base: manifest-bearing pkg lists base component first, exception pkg filename.

> | `base` | a pkg carrying a manifest lists `dev.mavergreen.base` as its first component | the pkg filename |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
