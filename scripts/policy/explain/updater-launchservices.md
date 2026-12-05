# updater-launchservices

State: implemented for installed updater bundle registration and retained
LaunchServices lookup receipts.

Implementation: `scripts/policy/inspect-updater-registration.sh`. Tier: runtime.

Artifact conformance reads the installed updater and its registered LaunchAgent.
The agent must name the registered executable and only pass `--background`.
The packaged plist fixture deliberately tests interactive arguments and an
alternate executable, including an override through the `Program` key.
Runtime coverage still needs the installed interactive menu action and a real
LaunchServices session for the updater relaunch.

Run `sh scripts/policy/inspect-updater-registration.sh PRODUCT NEW_REPORT`
from a native Mavericks session. It verifies the installed manifest, bundle
and LaunchAgent identities, checks the separate `--background` declaration, and
uses LaunchServices to look up the existing bundle ID. The report binds the
registered path and the installed file hashes and owners to that lookup.

Use `inspect-updater-registration.sh --verify PRODUCT RECEIPT EXPECTED_SHA256`
to verify a caller-trusted native lookup on any host. It checks the product's
registered path and identifiers, native Mavericks fields and the consistency
of LaunchServices status, path match and reported result.

On Mavericks 10.9.5, the lookup selected the exact installed app paths for
Shipyard `1.0.1003` (`dev.mavergreen.mavericks-shipyard.updater`) and Tailscale
`1.104.7-mavericks.19` (`dev.mavergreen.tailscale.updater`). The corresponding
root-owned LaunchAgents named the registered updater executable followed by
`--background`. The read-only lookup reports have SHA-256 values
`23abd4e56fdf61ca0c92ba7a3effad56c71d4c70639dc911f220d274b6f6286a`
and `c09a800a436a31ed046be2d2f50fe7f55cbae78e31cae72b56f84cfd5dedbded`,
respectively.

An earlier synthetic updater fixture let `/usr/bin/open` reach LaunchServices.
That attempted launch failed with status `-10810`. Intercepting its
`NSTask` launch restored the fixture's intended synthetic route. Installed
interactive launch, Sparkle authorization and NSWorkspace self-relaunch still
need their own observed runs.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### sparkle-updater:24 (2282–2290)

Binding: Finding: updater-launchservices: launch app via /usr/bin/open --args --user, updater self-relaunch NSWorkspace, never fork/exec/NSTask; background agent remains separate.

> - **A menu/systray "Check for Updates" MUST launch the updater via LaunchServices, not fork+exec.** Run
>   `/usr/bin/open "/Library/Application Support/Mavergreen/<short>-updater.app" --args --user`, NOT
>   `NSTask`/`exec.Command` on the executable inside `Contents/MacOS`. Sparkle's package install runs its
>   privileged helper via `AuthorizationExecuteWithPrivileges`, which needs a LaunchServices session; a
>   fork+exec'd host has none, so the install dies with `SUSparkleErrorDomain 4005` /
>   `errAuthorizationInternal (-60008)` (or hangs).
>   The updater itself relaunches with `--user` through `NSWorkspace`, never `NSTask` — the caller must too.
>   `--user` = interactive check; the daily LaunchAgent uses `--background` and is unaffected (it never
>   runs a privileged install).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
