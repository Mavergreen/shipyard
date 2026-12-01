# product-single-prefix

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/mavergreen.sh`. Tier: runtime.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:9 (129–139)

Binding: Interactive installation puts pinned-minimum cmake before shipyard; reject missing/older cmake. Whole prefixes, launcher-only farm, login PATH and independent updaters retain the stated layout.

>   **Installing shipyard: cmake first, then the pkg.** Install the [cmake product](https://github.com/Mavergreen/cmake/releases)
>   at or above `components/cmake/version`; shipyard's preinstall refuses an absent or older product.
>   Download shipyard from the latest release
>   (`gh release download -R Mavergreen/shipyard --pattern '*.pkg'`) and install it. It is a family
>   product like any other (see "Install layout and identity"): one whole prefix at
>   `/usr/local/mavergreen/shipyard` — modules, scripts and launchers — whose
>   `shipyard-cmake`, `shipyard-ctest` and `shipyard-cpack` the `mavergreen` helper links into
>   `/usr/local/mavergreen/bin` (never the bare `cmake`/`ctest`/`cpack`: its manifest excludes them).
>   `/etc/paths.d/mavergreen` puts that directory on every *login* shell's `PATH`, so open a new
>   terminal after the first install. The pkg also installs a Sparkle updater that keeps it current,
>   and cmake has its own updater. CMake lives at `/usr/local/mavergreen/cmake`.

### install-layout-and-identity:2 (2806–2809)

Binding: Finding:  product-single-prefix: product owns one /usr/local/mavergreen/<product> tree, upgrade replaces whole tree and uninstall removes it; commands/man discovery through farm.

> **Every product owns exactly one directory, `/usr/local/mavergreen/<product>/`.** What installed a
> file is readable from its path; an upgrade replaces the directory wholesale, so a file the newer
> payload stopped carrying is gone rather than left behind (Installer itself never removes one); and
> uninstall is complete. Commands and manpages are still found without the user doing anything.

### install-layout-and-identity:3 (2811–2826)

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

### the-manifest-product-mavergreen-plist:7 (2897–2897)

Binding: Finding:  manifest-generated/product-single-prefix: product short from --product equals containing tree directory.

> | `product` | `--product` | the short name; must equal the tree's directory name |

### new-project-checklist:24 (3853–3857)

Binding: Finding:  registry-member/product-single-prefix/stage-product-only/base-first: register product first, stage own tree and hooks via shared helper, product archive includes base via set_install_floor.

> 14. If it ships a `.pkg`: register its short name, pkg identifier and repo in shipyard's
>     `scripts/product-names` first; stage
>     everything under `usr/local/mavergreen/<short name>/`; get the install scripts and manifest from
>     `stage_product.sh` (product-specific steps as hooks); wrap with `set_install_floor.sh`, which
>     adds `dev.mavergreen.base`. See "Install layout and identity".

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
