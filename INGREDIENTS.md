# Build ingredients

Everything baked into what shipyard ships, and how a change to it reaches a release. shipyard no longer
compiles CMake: `shipyard-cmake`, `shipyard-ctest` and `shipyard-cpack` are launchers into the
Mavergreen cmake product, which shipyard pins and its pkg requires. The only thing shipyard compiles is
its Sparkle updater app, with clang22, alongside the CMake modules and shell scripts it has always shipped.
The compat guard's strict Objective-C analyzer is Drydock's `drydock-objc`, from a pinned Drydock release:
shipyard's `objc-*.sh` scripts fetch it and run it, and its pkg stages that release's reference set
(`share/drydock/objc/reference`, facts derived from the pinned SDKs and a floor runtime capture, with their
identities in its `manifest.json`) as `reference/objc`. No analyzer source, reference producer or
reference set lives in this repository any more; they are Drydock's. Drydock's `LICENSE` dedicates it to
the public domain, so shipping its reference set carries no notice obligation.

This repo is consumed through a **moving** tag. Fifteen repos pin `@v1`, so anything merged here reaches
all of them within minutes — which is why every push to `main` is a release whose version the
`counter` scheme derives (`scripts/release-version.sh --product shipyard`) rather than one bumped by
hand: `v<line>.N`, where N is one more than the largest N among the `v<line>.N` tags merged into the
commit.

| Ingredient | Pinned in | Renovate | On a bump |
|---|---|---|---|
| Sparkle 1.27.3 (updater framework) | `MavericksSparkle.cmake` (`mavericks_fetch_sparkle`) | ❌ **untrackable** by a standard manager: the version is a literal inside a CMake function, not a dependency declaration. Deliberate — Sparkle 1.x is the last line supporting 10.9, so a bump is a decision, not a routine update. | hand-edit, then the next push cuts a version like any other change |
| MacOSX10.9 SDK | `scripts/fetch_sdk.sh` (`MAVERICKS_SDK_URL` + `MAVERICKS_SDK_SHA256`, phracker/MacOSX-SDKs 11.3) | ❌ **untrackable**: pinned by SHA-256 against a frozen third-party release. There is no newer 10.9 SDK to move to; the pin exists to prove the bytes, not to track a stream. | n/a — a change here would mean a different SDK, which is a deliberate port decision |
| GitHub Actions (`actions/checkout@v7`, `actions/download-artifact@v8`, `actions/setup-python@v7`, `actions/upload-artifact@v7`, `softprops/action-gh-release@v3`) | `.github/workflows/*.yml` | ✅ native `github-actions` manager | automerges on green (`ship-if-green`), and the merge itself cuts the next shipyard version |
| `bats` (shell test driver) | installed by `.github/actions/install` from the platform package manager | ✅ tracked by the package manager, not pinned here | a new bats reaches CI on its next run; the suites are version-agnostic |
| cmake 4.4.4-mavericks.1 (the Mavergreen cmake product; role `shipped`, which the launchers run) | `components/cmake/version` | ✅ Renovate customManager (github-releases Mavergreen/cmake, `-mavericks.N` compared) | the pkg's preinstall `requires` cmake at or above the pin; `install@v1` installs that release (SHA256SUMS-verified) before shipyard; a bump runs shipyard's full CI against it and the merge releases shipyard |
| clang22 22.1.8-mavericks.12 (the family's LLVM 22, which compiles and links shipyard's Sparkle updater on every host) | `components/clang22/version` | ✅ Renovate customManager (github-releases Mavergreen/clang-22, `-mavericks.N` compared); fully automatic: the Linux archive is verified against the release's SHA256SUMS | `scripts/fetch_clang22.sh` fetches that release (the Linux archive and a pkg against its release's SHA256SUMS, or the installed one at that version); a bump rebuilds the updater in shipyard's full CI and the merge releases shipyard |
| mulle-xcode-to-cmake 0.9.1 (GPL-3.0; the Xcode-project source exporter, built for the host by `MavericksHostTools.cmake` and run only at build time, never shipped in a pkg) | `components/mulle-xcode-to-cmake/version`: REPO, REF, DIGEST and the SHA-256 of GitHub's tarball of that commit | ✅ Renovate customManager (git-refs on REF, moving DIGEST); TARBALL_SHA256 is written by hand after checking the tarball against the commit (the bump PR says how) | `fetch_pinned_source.sh` fetches and verifies that commit's tarball; the host-tool cache key includes the pin, so a bump rebuilds the exporter on next use |
| 7-Zip 26.06 (official ip7z/7zip Linux x64 reader; used only at build time by `extract_dmg.sh`, fetched on demand) | `scripts/7zz.pin` (`SEVENZIP_VERSION` + release archive `SEVENZIP_SHA256`) | ✅ Renovate customManager (github-releases ip7z/7zip); checksum refreshed by hand against official release asset metadata and downloaded bytes | `fetch_7zz.sh` verifies the archive on every call and checks the extracted reader version; bump PRs must update the checksum and prove real Linux DMG extraction before merge |
| stevedore 20261027.1 (the Mavergreen packager that writes and reads family pkgs) | `scripts/stevedore.pin` | ✅ Renovate customManager (github-releases Mavergreen/stevedore) | `scripts/fetch_stevedore.sh` fetches that release (SHA256SUMS-verified, `--version` checked); a bump runs shipyard's full CI against it and the merge releases shipyard |
| clang22 22.1.8-mavericks.16 / libclang for the Objective-C source receipt (`scripts/objc-source-inventory.sh` hands it to `drydock-objc receipt`, which loads its libclang; on a Mac and on x86_64 Linux, whose archive ships libclang from .16; libclang needs glibc 2.35) | `components/objc-receipt-clang/version` | ✅ Renovate customManager (github-releases Mavergreen/clang-22); fully automatic: the Linux archive is verified against the release's SHA256SUMS | `tests/objc-source-inventory-host-test.sh` on a Mac and in the Linux job |
| Drydock v0.10.0 (`drydock-objc`, the guard's strict Objective-C analyzer and source-receipt tool, on a Mac and on x86_64 Linux, and its reference set; the reference set ships in the pkg as `reference/objc`, the tool is fetched on first use) | `components/drydock/version` (the release tag) | ✅ Renovate customManager (github-releases Mavergreen/drydock); the Linux archive is verified against the release's SHA256SUMS (the fixture digest in `tests/fixtures/objc-api/provider-body.tool` is still written by hand; the bump PR says how) | `scripts/fetch_drydock.sh` fetches that release (a Mac: the installed `/usr/local/mavergreen/drydock` at that version, else the pkg through `fetch_product_pkg.sh`, verified against the release's SHA256SUMS; x86_64 Linux: the archive, verified against the release's SHA256SUMS); the pkg build stages its reference set; a bump must pass `tests/objc-guard-test.sh` on 10.9 and `tests/objc-source-inventory-host-test.sh` on a Mac and in the Linux job, and the merge releases shipyard |
| fleet (`mavergreen-fleet check`, the offline conventions engine `check-family-conventions.sh` runs first; on a Mac and on x86_64 Linux, fetched on first use) | `components/fleet/version` (the bare release tag) | ✅ Renovate customManager (github-releases Mavergreen/fleet); the archive is verified against the release's SHA256SUMS | `scripts/fetch_fleet.sh` fetches that release (a Mac: the installed `/usr/local/mavergreen/bin/mavergreen-fleet` at that version, else the universal archive; x86_64 Linux: the Linux archive) and checks its `--version`; a bump changes what every family repo's gate judges, so it lands after a clean family dry run, and the merge releases shipyard |
| shipyard's own version | `UPSTREAM_VERSION` (the **line**) + the `v<line>.N` tags merged into the commit (scheme `counter`) | n/a — first-party | every push to `main` cuts `v<line>.N`, one past the largest N released on that line; `@v1` moves to it |

No upstream release notes: shipyard is its own upstream -- it ports nothing, so there are no
someone-else's notes for a release to link.

## Release-doctrine surface

Four more scripts (`scripts/declared-state.sh`, `scripts/release-state.sh`,
`scripts/release-needed.sh`, `scripts/release-state-record.sh`) and one more reusable workflow
(`.github/workflows/reconcile.yml`) ship as of this release. Consumers reach all five the same way
they reach everything else here: through the moving `@v1` tag. What they do and how a product wires
them in is documented in the conventions skill, "A release is a declared state, not an event".

shipyard itself carries no `## Declared state` section. Its version is `v<UPSTREAM_VERSION>.N` by
its declared `counter` scheme (see `## Versioning` and the last row of the table above), so its own
state changes on every push, and every push already publishes by design. Adopting the digest path here would only
describe that status quo more slowly -- it is shipyard's declared exception, not a pattern to copy.

## Comment-reasons surface

`comment-reasons` ships here; fleet's `comments-cite` rule, run by `check-family-conventions.sh`, reads
it. A consumer adopts the rule by sweeping its own tree and committing its own `comment-reasons` (one
recognised tag per line — `platform`, `spec`); the rule passes, silently, in a repo that has not swept
yet. A repo that wants one declared exception states it under `## Conformance
deviations` below (`- comments: <reason>`), the same grammar `check-artifact-conformance.sh` already
reads. What the two tolerated reasons are, and the test that decides whether a comment is warranted at
all, is documented in the conventions skill ("Comments cite a reason").

**That grammar has a second reader.** `artifact-facts.sh` also parses this file's `## Conformance
deviations` section, so a `- comments: <reason>` line surfaces twice — once as a deviation for
`check-family-conventions.sh`, once as a `deviation comments <reason>` record in the artifact fact
stream. Harmless, since the conformance checker only consults records for checks it evaluates, but the
two subsystems share one namespace under one header.

## Versioning

- counter

## Trust

- trust: none: verifies checksums and signatures it was handed; TLS is the host curl, git and gh

## Conformance deviations

`check-artifact-conformance.sh` holds each release's artifacts to the family's schemes; the version
fits the `counter` scheme declared above. Machine-read by `artifact-facts.sh` as
`- <check>[:<glob>]: <reason>` (the reason is the rest of that one line):

- pin:scripts/*.pin: each is a KEY=VERSION pin a Renovate customManager bumps (ed25519, recaulk, renovate, stevedore), so a bump is a pins-only release whose generated notes say what moved. Reconsider if a .pin file ever holds anything but pins.
- unpinned:scripts/cut-release.sh: it reads a repo's newest release tag before and after the run it dispatched, to report what that run published; it fetches nothing and builds nothing. Reconsider if it ever downloads an asset.
- unpinned:scripts/audit-release-sdks.sh: the SDK-pinning acceptance audit exists to judge what each repo has shipped most recently, so it downloads each repo's newest release (verified against its SHA256SUMS). It builds and signs nothing. Reconsider if it is ever wired into a release path.
- unpinned:scripts/gen-conventions-grandfathered.sh: it grandfathers the arm64 slices each repo ships today, so it reads each repo's newest release and downloads its pkgs to inspect them. It builds, signs and publishes nothing. Reconsider if it is ever wired into a release path.
- unpinned:scripts/templates/shared-launcher.sh: the shared launcher it renders prints the latest installer command for an account with no install, as each agent installer's did. It fetches nothing itself. Reconsider if a product's README pins its install command.
- unpinned:tests/shared-launcher-test.sh: it asserts that the rendered launcher prints that latest installer command; the test fetches nothing. Reconsider with the template's.
- on-target: shipyard is unlikely to break on 10.9, and when it does a consumer's own 10.9 job or the maintainer finds out quickly, so its CI and release run no VM job; its on-target tests are in tests/maintainer-tests, run by hand on the 10.9 box. Reconsider if a shipyard release breaks on 10.9 and nobody notices before a consumer ships it.
- toolchain-names:MavericksMode.cmake: it is the refusal a stale cache meets, so it names the variable the unified toolchains removed. Reconsider when check 41 retires.
- release-decision:.github/workflows/reconcile.yml: the nightly backstop only decides whether to dispatch release.yml, whose version-check then makes the whole decision with release-decision.sh, so it asks the one question release-decision.sh wraps (release-needed.sh --own-code). Reconsider if the backstop ever publishes without dispatching release.yml.
