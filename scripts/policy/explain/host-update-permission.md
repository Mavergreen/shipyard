# host-update-permission

State: implemented for review of supplied controller updates of Shipyard.

Implementation: `scripts/policy/host-update-eligibility.sh`. Tier: decision.

Use `host-update-eligibility.sh local PROPOSAL EVIDENCE_DIR` on the intended
host. `review` checks the same proposal offline using its stated OS, host
and architecture. PROPOSAL is a complete `shipyard-policy/v1` stream with
exactly seven identity fields.

- `session-role` is `controller` or `subagent`, from the caller's trusted context.
- `session-host` and `install-host` name the initiating and destination machines.
- `operating-system` and `host-arch` name the destination platform.
- `release-tag` and `release-revision` select the precise public release.

The evidence directory contains retained public provider responses
`release.json` and `ref.json`, the release's `SHA256SUMS`, and the
artifact selected by the supported delivery route. The helper binds the
artifact hash to both provider metadata and the release checksum list. The
reported method is the noninteractive installer on Darwin or the released
Shipyard x86_64 archive on Linux. A subagent or remote destination fails,
and unresolved release bytes block. The helper emits no execution authority.
The controller separately applies its operative execution permissions and
records any update that breaks the host.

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
