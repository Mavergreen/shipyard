# host-update-permission

State: planned migration; no executable enforcement is claimed.

Contract: A family controller session may install a published shipyard release on its own host under standing permission only after verifying the selected release checksums. Mac uses sudo -n installer; Linux uses the verified archive. A subagent never installs under this grant or runs sudo, instead asking its controller. Higher-priority execution permissions remain binding; revisit after a granted update breaks a host.

Intended home: `scripts/lifecycle-preflight.sh`.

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
