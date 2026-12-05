# updater-launchservices

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `updater/main.m.in`. Tier: runtime.

Artifact conformance reads the installed updater and its registered LaunchAgent.
The agent must name the registered executable and only pass `--background`.
The packaged plist fixture deliberately tests interactive arguments and an
alternate executable, including an override through the `Program` key.
Runtime coverage still needs the installed interactive menu action and a real
LaunchServices session for the updater relaunch.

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
