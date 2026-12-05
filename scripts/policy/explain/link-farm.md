# link-farm

State: implemented through the installed helper. It links the
selected and versioned exports into the family farm. The installed
base supplies the login-shell path files. Shipyard exports its named
CMake launchers for non-login use and preserves its compatibility links
inside the product tree. The install action publishes the same farm
directory through `GITHUB_PATH`.

Implementation: `scripts/mavergreen.sh` and the installed base.
Tier: installed helper operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:9 (129–144)

Binding: Preserve installed layout/minimum cmake and separate updaters. Standing update authority is controller-session/own-host/published-verified-release only, never subagent sudo or a bypass of higher execution permissions; revisit after a host-breaking update.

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
>   **Standing permission to update shipyard.** Every family session may install a published shipyard
>   release on its own host without asking the maintainer: the release's pkg, verified against that
>   release's `SHA256SUMS`, then `sudo -n installer -pkg … -target /` (on Linux, the release's Linux
>   archive, verified the same way). A subagent never does this, and never runs `sudo`; it asks the session
>   that dispatched it. Revisit when an install made under this permission breaks a host.

### shipyard-consume-its-facilities-never-hand-roll-them:10 (146–153)

Binding: Use launchers everywhere; append installed prefix after developer entries, enforce paired/minimum cmake on macOS only, retain compatibility links and give a missing-product hint.

>   **Configure, test and package with `shipyard-cmake` / `shipyard-ctest` / `shipyard-cpack`** — in
>   workflows and in `build/*.sh` alike. These POSIX sh launchers exec the sibling cmake product's tools.
>   `shipyard-cmake` appends shipyard's prefix to `CMAKE_PREFIX_PATH`, after the developer's entries.
>   On macOS, `MavericksShipyardConfig.cmake` accepts only a cmake product paired with a shipyard
>   (`<prefix>/cmake/bin/cmake` beside `<prefix>/shipyard/bin/shipyard-cmake`) at or above the
>   pinned upstream version. Foreign and older cmakes are refused by name. Linux skips this refusal.
>   Compatibility links at `shipyard/bin/{cmake,ctest,cpack}` keep existing build directories
>   regenerating. A missing cmake product produces an installation hint, not a dangling farm link.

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

### install-layout-and-identity:4 (2853–2859)

Binding: Finding:  link-farm: one family farm in paths.d, no product links /usr/local/bin; non-login shell GUI/launchd/CI use absolute path or action GITHUB_PATH; revisit failed real workflow.

> **Discovery is one family link farm on the path, never links in `/usr/local/bin`.** `path_helper`
> reads `paths.d` for every login shell, identically on 10.9 and modern macOS, and a farm of our own
> can never collide with Tigerbrew, MacPorts-in-`/usr/local` or hand-built software. The cost:
> already-open shells, launchd jobs, GUI apps (IDEs) and CI steps never run a login shell and do not
> see it, so they use the absolute path, `/usr/local/mavergreen/bin/<cmd>` — on a macOS runner, `install@v1`
> adds that directory to `$GITHUB_PATH` for the job. Reconsider if a real user workflow cannot be made to work
> through `paths.d` plus absolute paths.

### the-helper-mavergreen:5 (2970–2970)

Binding: Finding:  link-farm/selection-preserved: link creates line-suffixed and selected bare links idempotently.

> | `link <product>` | creates its `<cmd>-<line>` links, and the bare names if it is (or becomes) selected; idempotent |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
