# updater

State: implemented in final artifact conformance. A packaged Sparkle
updater must have the registered bundle path and identifier and exactly
one matching job at its LaunchAgent path. Conformance checks the
installed plist path and Label together. The job must select that bundle's
registered executable and pass `--background` as its only option. The shared
builder supplies the updater identity and staging supplies its daily-check
LaunchAgent.

Implementation: `scripts/stage_updater.sh` and
`scripts/check-artifact-conformance.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### mavergreen-project-conventions:2 (8–12)

Binding: One upstream becomes a 10.9-compatible package with Sparkle through the shared helper/release shape. Linux or modern-Mac CI builds exclude a 10.9 build runner; local developer builds remain first-class.

> Mavergreen repos (`github.com/Mavergreen/*`, checked out as `mavergreen-*`) each build one upstream thing into a **Mac OS X 10.9
> (Mavericks)**-compatible `.pkg` with a **Sparkle** auto-updater, on a Linux or modern-Mac runner,
> with **no 10.9 build runner anywhere**. They share a CMake/Renovate helper (`Mavergreen/shipyard`)
> and a common release/versioning shape. This skill is the family's conventions plus the judgment calls
> that copying one repo can't teach.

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

### shipyard-consume-its-facilities-never-hand-roll-them:30 (235–235)

Binding: Use the shared Sparkle builder/stager with framework self-fetch, not bespoke Sparkle wiring.

> | `mavericks_add_updater_app` · `MavericksSparkle` · `stage_updater.sh` | builds/stages the Sparkle updater (self-fetches the framework) | wiring Sparkle by hand |

### where-a-product-may-install:11 (3173–3173)

Binding: Finding: updater/updater-identity: top-level SUFeedURL updater path/id/agent registry-derived and every updatecheck label matches; exception pkg filename.

> | `updater` | a Sparkle updater (a top-level bundle with `SUFeedURL`) is `Library/Application Support/Mavergreen/<short>-updater.app` with bundle id `<pkg identifier>.updater`; a pkg with an updater installs the LaunchAgent `<pkg identifier>-updatecheck`; every launchd Label containing `updatecheck` is that one | the pkg filename |

### new-project-checklist:7 (3832–3837)

Binding: Finding:  upstream-notes-hook/notes-files/notes-sentence/updater/org-secret-only: port hook, per-tag one-sentence changes files, no new legacy prose README, updater target, no repo secret setup.

> 6. `build/upstream-release-notes-url.sh` (a port: where upstream's notes for a version live — see
>    Release notes); no `release-notes/README.md`, since each release adds its own
>    `release-notes/<TAG>/`, whose notes are `release-notes/<TAG>/changes/<slug>` files of one sentence
>    each, checked by `check-release-sentence.sh` (see Release notes), never a prose
>    `release-notes/<TAG>.md`; Sparkle updater target. (`SPARKLE_PRIVATE_KEY` is an org secret the
>    new repo already sees, being public -- set nothing; see Sparkle updater.)

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
