---
name: mavergreen-conventions
description: Use when creating or modifying a Mavergreen project — its release workflow, Renovate/automerge config, versioning, shipyard usage, or Sparkle updater — when deciding whether a deviation from the family conventions is warranted, or when asked to queue, track or note a work item, backlog entry, todo, bug or feature for later (it goes in .superpowers/QUEUE.md, never a GitHub issue).
---

# Mavergreen project conventions

Mavergreen repos (`github.com/Mavergreen/*`, checked out as `mavergreen-*`) each build one upstream thing into a **Mac OS X 10.9
(Mavericks)**-compatible `.pkg` with a **Sparkle** auto-updater, on a Linux or modern-Mac runner,
with **no 10.9 build runner anywhere**. They share a CMake/Renovate helper (`Mavergreen/shipyard`)
and a common release/versioning shape. This skill is the family's conventions plus the judgment calls
that copying one repo can't teach.

**Core rule: match the family unless the upstream or product genuinely differs — and when you deviate,
say so in a comment or PR describing why.** A silent deviation reads as a mistake; a documented one reads
as a decision.

**Each product leaves Mavericks easier to target than it found it.** Mavergreen is not only making
things for Mavericks; it is making it systematically, incrementally and persistently easier to make
things for Mavericks. A fix a product needed goes *up* into a shared home — shipyard, Recaulk, the
toolchains, or upstream itself — never *sideways* into the next repo. A per-repo workaround is debt:
declare it as a deviation whose reason names the shared fix that would retire it. When work hits
something hard, record it where the family will act on it (shipyard's queue, or a spec), not only in
the product's own notes.

**On-target/off-target parity: developing UNDER Mavericks and developing under modern macOS are
equally first-class, and a design that degrades either side is rejected on those grounds.** This is a
standing constraint on designs, not a preference to trade away when one side is cheaper — and the
cheaper option is usually the one that degrades. It applies wherever a design could serve one kind of
developer better than the other: what a `.pkg` installs, what a script assumes about its host, which
box a test can run on, which arch an artifact carries. Where the two genuinely cannot be served by one
artifact, ship one artifact that decides *for* the developer rather than two that make them choose:
**choosing wrong is silent**, and the person who chose wrong is the one least able to notice. shipyard's
own `.pkg` is the worked example — it carries both updater slices and a postinstall that picks by
hardware, because an x86_64-only updater would be cheaper and match every other family product while
prompting for Rosetta on Apple Silicon.

**x86_64 by default; arm64 only with a reason.** A product exists for Mavericks, so it ships x86_64
only. An arm64 slice is a deviation, declared in `INGREDIENTS.md` as `- arm64:<glob>: <reason>`, and
it is warranted only when the thing is used in CI or by developers to produce, test or investigate
Mavericks artifacts: a toolchain, cmake, shipyard's own updater, the static half of a
reverse-engineering tool. The reason names that use. A library gets an arm64 slice only for a real
arm64 consumer, never speculatively. Parity is about *developers'* tools, not about shipping Mavericks
products for Apple Silicon. A product spec that plans a universal build without such a reason is
following a retired direction (universal-by-default never landed); correct the spec.
The glob is matched against the install path in the pkg (`usr/local/mavergreen/cmake/bin/*`), never a
build script's path; a bare `- arm64: <reason>`, or a glob of nothing but wildcards, is refused.
Conformance fails a pkg whose Mach-O carries an arm64 slice that no declaration covers; the Sparkle
updater's slices are exempt (only the registry's updater bundle, where the registry derives one). A repo that declares one has a `modern-smoke` job in
`release.yml`, on a `macos-*` runner, that runs the arm64 slice and that publish needs (check 37).
A pure-Go arm64 slice is declared `- arm64-pure-go:<glob>: <reason>` instead, and conformance proves it
on Linux in place of the job (see "Pure-Go arm64 slices are proven on Linux", below).

**A repo has no secrets to set. Never list one as a setup or release step.** `SPARKLE_PRIVATE_KEY`,
`MAVERICKS_VM_KEY` and `PINS_BOT_PRIVATE_KEY` are ORGANIZATION secrets, and every public Mavergreen
repo already sees them; `gh api repos/Mavergreen/<repo>/actions/organization-secrets --jq
'[.secrets[].name]'` shows it. Agents keep telling the maintainer to add them to a new repo; that is
wrong. Never add a repo-level secret of those names either: it shadows the org one, so a key rotation
would miss that repo. The repo must be public for them to arrive (see "Creating a family repo").

## Canonical templates (copy these, not the others)

The family has an older/simpler variant and a current/mature variant. **Start from the mature one.**

| Copy from | For | Notes |
|---|---|---|
| **mavericks-golang** | the whole modern shape: `UPSTREAM_VERSION` + `build/version.sh`, green-gated `release.yml`, `.github/renovate.json` | most complete reference |
| macho-tools, container-tools | the **deliberate-publish** release model (see below) | when you don't auto-cut on main |

## shipyard: consume its facilities, never hand-roll them

- Install via its **action**: `uses: Mavergreen/shipyard/.github/actions/install@v1`. On a macOS
  runner it verifies and installs the pinned cmake product first, then shipyard's released `.pkg`.
  It adds `/usr/local/mavergreen/bin` to `$GITHUB_PATH` (a
  job's steps are not login shells, so `paths.d` never reaches them) and exports `SHIPYARD_SCRIPTS`
  (`/usr/local/mavergreen/shipyard/share/cmake/MavericksShipyard/scripts`). Consume the CMake
  side with `find_package` — **no `CMAKE_PREFIX_PATH`, no vendored copy, no hand-run `--install`.**

  **Linux build: the same steps as on macOS, nothing product-specific.**

  ```yaml
  - uses: Mavergreen/shipyard/.github/actions/install@v1
  - run: shipyard-cmake --preset x86_64 && shipyard-cmake --build --preset x86_64
  - run: shipyard-ctest --preset x86_64
  ```

  On Linux install@v1 first checks every tool shipyard and a build need
  (`linux-prerequisites.sh`: cmake, make, curl, git, tar, gzip, cpio, xz, python3 with PyYAML, CA
  certificates), installing the missing ones with apt as root or under `sudo -n`, else failing once
  naming them all. So no product keeps an apt list for shipyard. It then lays down the pkg's own
  `/usr/local/mavergreen/shipyard` from the ref you pinned, staged as the pkg is
  (`stage-shipyard-prefix.sh`, `package-pkg.sh --tree-only`; a test holds the trees equal, less the
  updater), links the launchers into `/usr/local/mavergreen/bin` on `PATH`, and points
  `SHIPYARD_SCRIPTS` and `MavericksShipyard_DIR` into it. There the launchers run the host's
  `cmake` (a consumer's stand-in `cmake` must not exec `shipyard-cmake`: the launcher refuses the
  loop), and the toolchain file gives every compiler not named the pinned clang22 with its
  `ld64.lld`. Never hand-roll `-DCMAKE_TOOLCHAIN_FILE`/`-DCMAKE_C_COMPILER` on Linux. Without root,
  `sudo -n` or a writable `/usr/local/mavergreen`, the prefix is `~/.local/mavergreen/shipyard`, said
  on stderr. Revisit when the cmake product ships a Linux build, or a family Linux build needs a
  tool the list lacks (add it there, not to the product).

  The updater is no exception: `build_updater.sh` builds it on Linux, a modern Mac and 10.9 alike
  ("The updater builds with clang22"). Package tests read the pkg with `pkg_read.sh` (`list`, `facts`,
  `plist`, `payload`), never `pkgutil`, `lsbom` or PlistBuddy, so they run on Linux too.
  The package test runs in full on Linux, uninstall included: export `STEVEDORE` (from `fetch_stevedore.sh`) and the pkg's postinstall and `$ROOT/usr/local/bin/mavergreen --root "$ROOT" uninstall SHORT` read the manifest with it.

  To install another family product, pass `with: { products: "SHORT@TAG ..." }`: its requires come
  with it, so never hand-roll a `gh release download` plus `installer`. On Linux each product lands at
  the same `/usr/local/mavergreen/SHORT` as its pkg, owned by the runner user and marked by the pkg's
  own `mavergreen.plist`: its release's `SHORT-TAG-linux-x86_64.tar.gz` when it has one, else its pkg's
  host-neutral payload, and `sdk10-9`/`sdk11-3` from `fetch_sdk.sh`; `fetch_clang22.sh` uses that same
  clang22 prefix. Path parity is the point (Go build IDs hash absolute toolchain paths). A prefix holds
  **one version**, and nothing swaps the version a caller already resolved: `install-products.sh`
  stages a replacement beside the prefix and renames it in whole, and `fetch_clang22.sh` never
  replaces a prefix that holds another release, putting its pin in the per-user cache beside it (one
  job can need two: a product's own clang22 pin and shipyard's `objc-receipt-clang`), saying so on
  stderr, without path parity for that one. Revisit when a Linux runner lacks sudo, or when a build
  that needs path parity is handed the side-by-side copy. A Linux
  host with no root, no working `sudo -n` and no writable `/usr/local/mavergreen` (a container run as
  a bare uid) has `fetch_clang22.sh` fall back to its per-user cache, saying so on stderr: that trigger
  firing in a container, not on a runner, so it is not yet the revisit.

  On every runner it also makes **PyYAML** importable for the job's own `python3` (`pip --user`,
  only when missing; it never swaps in another interpreter). The conventions gate needs it to parse
  workflows, and a product repo's suite runs that gate in its release job. So a repo neither
  provisions PyYAML itself nor skips the gate for want of it: both were tried (drydock and pi
  provisioned their own, fd and rg skipped), and a skipped gate checks nothing.

  **Installing shipyard: cmake first, then the pkg.** Install the [cmake product](https://github.com/Mavergreen/cmake/releases)
  at or above `components/cmake/version`; shipyard's preinstall refuses an absent or older product.
  Download shipyard from the latest release
  (`gh release download -R Mavergreen/shipyard --pattern '*.pkg'`) and install it. It is a family
  product like any other (see "Install layout and identity"): one whole prefix at
  `/usr/local/mavergreen/shipyard` — modules, scripts and launchers — whose
  `shipyard-cmake`, `shipyard-ctest` and `shipyard-cpack` the `mavergreen` helper links into
  `/usr/local/mavergreen/bin` (never the bare `cmake`/`ctest`/`cpack`: its manifest excludes them).
  `/etc/paths.d/mavergreen` puts that directory on every *login* shell's `PATH`, so open a new
  terminal after the first install. The pkg also installs a Sparkle updater that keeps it current,
  and cmake has its own updater. CMake lives at `/usr/local/mavergreen/cmake`.
  **Standing permission to update shipyard.** Every family session may install a published shipyard
  release on its own host without asking the maintainer: the release's pkg, verified against that
  release's `SHA256SUMS`, then `sudo -n installer -pkg … -target /` (on Linux, the release's Linux
  archive, verified the same way). A subagent never does this, and never runs `sudo`; it asks the session
  that dispatched it. Revisit when an install made under this permission breaks a host.

  **Configure, test and package with `shipyard-cmake` / `shipyard-ctest` / `shipyard-cpack`** — in
  workflows and in `build/*.sh` alike. These POSIX sh launchers exec the sibling cmake product's tools.
  `shipyard-cmake` appends shipyard's prefix to `CMAKE_PREFIX_PATH`, after the developer's entries.
  On macOS, `MavericksShipyardConfig.cmake` accepts only a cmake product paired with a shipyard
  (`<prefix>/cmake/bin/cmake` beside `<prefix>/shipyard/bin/shipyard-cmake`) at or above the
  pinned upstream version. Foreign and older cmakes are refused by name. Linux skips this refusal.
  Compatibility links at `shipyard/bin/{cmake,ctest,cpack}` keep existing build directories
  regenerating. A missing cmake product produces an installation hint, not a dangling farm link.

  **A GitHub Action's own checkout has no `.git`.** The runner unpacks an action as a tarball, not a
  clone, so anything inside `install@v1` that tries to derive a version by reading tags
  (`release-version.sh`'s normal method) finds no repository and silently falls back to the bare
  line — every consumer's installed shipyard once reported `"1.0"` this way, an unidentifiable
  install. `scripts/resolve-action-version.sh` is the fix: it resolves the version from the *ref the
  consumer pinned* (`@v1`, `@v1.2.3`) against the remote instead of trying to derive it from commits
  that were never checked out. Any action that needs to know its own version, not just shipyard's,
  hits this same wall.

  Point **GUI/IDE tooling** (CLion, VS Code's CMake Tools, an Xcode wrapper) and launchd jobs at
  `/usr/local/mavergreen/bin/shipyard-cmake`, by absolute path, as their CMake executable. They never
  run a login shell, so `paths.d` does not reach them and a bare `shipyard-cmake` is not found; and an
  IDE's bundled cmake is one of the ones the config refuses, a failure that surfaces as an
  unexplained configure error inside the IDE.

  CMake.app (`cmake-gui`) uses its own bundled CMake and cannot be pointed at the launcher.
  It can open a build directory first configured with `shipyard-cmake`.

  **The cmake product has no HTTPS downloader.** `file(DOWNLOAD https://…)` and HTTPS
  `FetchContent` fail with "Unsupported protocol". Its [README](https://github.com/Mavergreen/cmake#readme)
  documents the limit and offline FetchContent pattern. Fetch with `mavericks_fetch.sh`
  (tarball, pinned SHA-256), `clone_pinned.sh` (git, pinned digest), or `fetch_pinned_source.sh`
  (a commit's tarball, pinned SHA-256).

  `--install` is for **developing shipyard itself**. Install into a prefix of your own and override
  one configure with `CMAKE_PREFIX_PATH=<that prefix> shipyard-cmake …`; it is searched first, so the
  launcher appends the installed prefix after yours. The dev copy needs no cmake beside it.
- `@v1` is the **moving major tag**; Renovate's native github-actions manager tracks it — **no custom
  manager, no SHA pin, no marker comment** for it. It moves **automatically**: shipyard's `release.yml`
  runs on every push to `main`, derives the version with `scripts/release-version.sh` (shipyard declares `counter`:
  `v1.0.N`, the last tag's N+1), publishes a GitHub Release for the immutable
  `vX.Y.Z`, and fast-forwards `@v1` to that commit. So a shipyard change reaches consumers by **pushing
  `main`** — never move `@v1` by hand, and there's no separate "publish" step to run.
  **The fast-forward happens only AFTER publish succeeds**, and publish needs the build, the key scan
  and the Linux suites (`linux`): `@v1` must never name a version that failed to release, because
  fifteen repos would consume it within minutes of the move. shipyard runs no macOS job and no 10.9 VM
  job: it is unlikely to break on 10.9, and a break is found quickly. Its tests that need a 10.9 box or
  a modern Mac are listed in `tests/maintainer-tests`, by box, and run by hand: after a release that
  changes the installer, the updater or the 10.9 path, run `sh scripts/maintainer-tests.sh BOX` on each box.
- **After `install@v1`, use `$SHIPYARD_SCRIPTS`** — the action exports the installed scripts dir.
  **Everywhere else, source `msc.sh`**: copy `$SHIPYARD_SCRIPTS/templates/msc.sh` to your repo's
  `build/msc.sh` and `. build/msc.sh`. It honours `SHIPYARD_SCRIPTS` when CI has set it, and otherwise
  asks `shipyard-cmake` (from `PATH`, else `/usr/local/mavergreen/bin/shipyard-cmake`, so a shell
  that predates the install still works) where `find_package(MavericksShipyard)` lands — so a
  `CMAKE_PREFIX_PATH` dev override moves the scripts together with the modules. The gate requires your copy to match the
  template **byte for byte**: eleven hand-kept copies had already drifted into three variants. Change
  it in shipyard, not in your repo.
- Reuse a sibling checkout of shipyard locally; don't duplicate its logic.
- **A product that copies scripts out of shipyard copies their closure.** `sh "$SHIPYARD_SCRIPTS/script-closure.sh" NAME...`
  prints, sorted, every path under `scripts/` the named scripts need at run time (themselves, what they source
  or run beside them, and the pin or data files those read), transitively. Longboat and any other copier asks
  it instead of keeping its own list, so a helper a script grows later (`fetch_stevedore.sh`, `stevedore.pin`,
  `fetch-release-pkg.sh`, `source-date-epoch.sh`) arrives with it. It is a static scan of non-comment lines,
  so a sibling named through a computed path is missed, and so is a file outside `scripts/` (`../components`, `../updater`).

**Pinning shipyard: `@v1` normally, `@vX.Y.Z` when you need to stand still.** `@v1` is a *moving*
tag — it advances on every push to shipyard's `main` and reaches every consumer within minutes, which
is what makes a shared fix propagate for free. The cost is that a bad shipyard reaches everyone just as
fast: on 2026-09-09 a defect in conventions check 7d reddened two repos within the hour.

Since shipyard cuts `v1.0.N` on every push (`scripts/release-version.sh`, scheme `counter`), every one of those
pushes is a real, downloadable, pinnable release. So when `@v1` breaks you and you cannot wait for a
fix, pin the previous version — `uses: Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1.0.<N>`,
where `<N>` is a real patch number from `gh release list -R Mavergreen/shipyard` (pick the release
before the bad one) — and move back to `@v1` afterwards. Say why in the diff, so the pin has an exit.
Never copy a specific `<N>` from this doc: the count advances on every push to shipyard's `main`, so
any literal written here is stale by the time you read it — always look up the current one.

`gh release list -R Mavergreen/shipyard` shows what is available;
`gh api repos/Mavergreen/shipyard/git/ref/tags/v1 --jq .object.sha` says where `@v1` points now.

**Use its facilities for 10.9-correctness — do NOT reinvent SDK fetching, floors, build-mode handling,
updaters, signing, or compat checks:**

| Facility (CMake fn · script) | Does | Don't hand-roll |
|---|---|---|
| `mavericks_build_mode` · `MavericksMode` · `mavericks_mode.sh` | reports the build host: `mavericks` on a 10.9.x host, `modern` anywhere else | arch/host detection |
| `mavericks_fetch_sdk` · `fetch_sdk.sh` | the pinned, integrity-checked MacOSX10.9 SDK | fetching an SDK yourself |
| `RequireAppleClang` | enforces Apple `/usr/bin/clang` for a configure that still declares it; every caller is a leftover, not an exception (see "The compiler: clang22 on every host") | assuming the toolchain |
| `mavericks_assert_binary_compatible` · `MavericksCompatGuard` · `assert_binary_compatible.sh` | proves a built binary is 10.9-safe (floor + recorded SDK + symbol set; with `OBJC_STRICT`, every Objective-C send) | a bespoke compat check |
| `mavericks_add_updater_app` · `MavericksSparkle` · `stage_updater.sh` | builds/stages the Sparkle updater (self-fetches the framework) | wiring Sparkle by hand |
| `apply_patches.sh SRC PATCHDIR` | applies `PATCHDIR/*.patch` to an unpacked source once, in name order with no fuzz; records their SHA-256s in `SRC/.mavergreen-patches`, no-ops on the same set, refuses a tree patched with another | a hand-rolled `patch` loop |
| `build_component_pkg.sh` · `set_install_floor.sh` | builds a component `.pkg`; stamps the 10.9.5 install floor on a product `.pkg` (see "Seam hosts", below) | `pkgbuild`, `productbuild`, editing the pkg Distribution |
| `sign_and_appcast.sh` · `gen_appcast.sh` | EdDSA-signs + renders the appcast (fetches `ed25519-sign` via `gh`) | rolling your own signing |
| `mavericks_fetch` · `MavericksFetch` · `mavericks_fetch.sh` (`shipyard_fetch_pinned`, `shipyard_fetch_verified`) | fetches a tarball against a pinned SHA-256 | ad-hoc `curl` |
| `shipyard_curl URL OUT\|-` · `mavericks_fetch.sh` | one download, retried from scratch on a reset, a stall, HTTP 429 or 5xx (up to `SHIPYARD_FETCH_TRIES`, default 5); a 404 fails at once; `OUT` appears only complete, and `-` prints the body only after the attempt that succeeded; runs on 10.9's curl 7.30 | a bare `curl`, or `curl --retry` (it does not retry a connection reset) |
| `fetch_pinned_source.sh` | a GitHub source at its pinned commit, as GitHub's tarball of it, verified by a pinned SHA-256 and extracted afresh: no git | `curl … \| tar` of an archive URL |
| `pkg_read.sh` | a family `.pkg` read the same way on every host: `expand`, one component's `payload`, its `list` (the format of `lsbom -p fmug`), the manifest's `plist` keys, and `facts` (identifiers, versions, install-location, `hostArchitectures`, the OS floor, scripts) | `pkgutil`, `lsbom` or PlistBuddy in a package test, or a hand-rolled `gzip -dc Payload \| cpio` |
| `build_updater.sh` | a product's Sparkle updater `.app` from its inputs, per arch with clang22 and merged, on Linux, a modern Mac or 10.9 | a per-repo copy of the per-arch configure and `lipo-merge-tree.sh` merge |
| `fetch_product_pkg.sh` | one component of a pinned Mavergreen release's `.pkg` (`librecaulk.a` out of Recaulk's, say), verified against that release's `SHA256SUMS`, picked by the identifier the registry gives its short name, extracted afresh through `pkg_read.sh`; runs on 10.9 and Linux | `pkgutil --expand-full` (absent on 10.9), or a per-repo copy of this fetch |
| `cc-env.sh [--sh] [--arch ARCH] [CLANG22_PIN_DIR]` | one arch's C/C++ cross environment for a script-driven build: clang22's `CC`, `CXX` and llvm- tools, `SDKROOT` (`fetch_sdk.sh --arch`), `MACOSX_DEPLOYMENT_TARGET` (`shipyard_sdk_floor`), and `CFLAGS`/`CXXFLAGS`/`LDFLAGS` carrying `--target`, the floor and `-isysroot` (arm64 also `--no-default-config`, lld and the SDK's libc++ headers); refuses an arch `sdk-pins.sh` has no rule for, and arm64 on 10.9 | hand-written `--target`, floor or `-isysroot` flags for an upstream `Configure` or Makefile |

**Seam hosts.** `build_component_pkg.sh`, `set_install_floor.sh`, `build-base-component.sh`,
`package-system-replace.sh` and the pkg readers (`artifact-facts.sh`, `fetch_product_pkg.sh`)
run on any host, through stevedore, the C packager that `fetch_stevedore.sh` fetches at the version
`scripts/stevedore.pin` names. None of them needs `pkgbuild`, `productbuild`, `pkgutil` or `PlistBuddy`, or a
macOS host. A pkg's bytes depend only on the staged tree, the arguments and the mtime. The mtime is
`SOURCE_DATE_EPOCH`, else the commit time of `$MAVERICKS_ROOT` when that is a git work tree, else the current
directory's repo (saying on stderr which one), else the seam fails (`source-date-epoch.sh`). A product's own build exports that same value as `SOURCE_DATE_EPOCH` too: vendored builds stamp the clock otherwise (OpenSSL's `mkbuildinf.pl`, through `openssl-src` or its own Configure, writes "built on: <date>" and so a new LC_UUID), and build-equivalence reports the difference as bytes. A 10.9 box
without the Command Line Tools has no git, so a caller there sets `SOURCE_DATE_EPOCH`; one that runs a seam
from outside the product repo sets `SOURCE_DATE_EPOCH` or `MAVERICKS_ROOT`. `MAVERICKS_ROOT` must be exported to reach the seams; a bare shell variable does not. As root (euid 0, so `sudo` too)
`fetch_stevedore.sh` caches in root's own home (from the passwd entry, not the caller's `$HOME`) unless `STEVEDORE_CACHE` is given. Reading a Mach-O
off macOS takes `LIPO`, `OTOOL` and `NM` overrides (`macho-slices.sh`, `macho-cxxabi.sh`). The seams fetch stevedore over the
network on first use, cached, unless `STEVEDORE` names a binary of the pinned version;
`STEVEDORE_RELEASES` and `STEVEDORE_CACHE` replace its source and cache, and the product's
`MAVERGREEN_RELEASES` and `MAVERGREEN_PKG_CACHE` never reach it.

**Shipyard's shell helpers are named `shipyard_*`** (`shipyard_curl`, `shipyard_fetch_verified`,
`shipyard_sdk_pin`, `shipyard_stop_gui_instance`, ...). The old `mav_*` names are gone (2026-10-15).
A release tagged before its repo moved to them rebuilds only against a shipyard that still had them:
rebuild a tag with the shipyard version it was built with, never the newest.

**`MAVERGREEN_PROGRESS=1` makes the fetch scripts report progress.** Set it and `mavericks_fetch.sh`
(and so `fetch_sdk.sh`, `fetch_pinned_source.sh`, `fetch_sparkle_framework.sh`) say what they are
doing on stderr: downloading, verifying and unpacking. At a terminal the download shows curl's progress
bar; anywhere else, whole lines only, never a carriage return. Unset, or any value but `1`, output is
exactly what it was, so CI logs and every existing consumer see no change. Stdout is untouched. A
retried download says so on stderr whatever the setting: one `shipyard_curl:` line per retry, and one
when it gives up. A product that drives a fetch for a person at a terminal (Longboat) sets it; a build
script does not.

## The compiler: clang22 on every host

**Products build with clang22 on every host, and nothing a build needs comes from the Command Line
Tools.** `fetch_clang22.sh` gives the host's clang22: the pinned Linux archive at `/usr/local/mavergreen/clang22` on Linux, `clang22-cross`
on a modern Mac until clang-22 merges, `clang22` on 10.9. Its `clang.cfg` is part of the compiler: it places
`librecaulk.a` at the tail of the inputs, before the driver's `-lSystem`, so a Recaulk fix to a 10.9
function (posix_spawn; pselect in 20261107.1) reaches every product at its next build, with no
per-product plumbing. A link that must stay Recaulk-free (a toolchain's own test fixtures, a probe)
passes `--no-default-config` (through rustc, `-C link-arg=--no-default-config`) rather than stripping
flags or calling the driver's `.bin` directly. clang22's `llvm-*` tools stand in for Xcode's: no `xcrun`, no Command Line Tools
`ld64`, `libtool`, `ar`, `otool`, `lipo` or `nm`, on any host. This is the step toward a family-owned
distribution that replaces the Command Line Tools.

**Linux's C++ library is built, not shipped.** clang22's Linux archive carries a libc++ for Darwin
targets only, so a Linux build's own host tools (Rust's `LINUX_HOST_CXX`) take
`fetch_host_libcxx.sh PIN_DIR CLANG22_PREFIX`: static `libc++.a` and `libc++abi.a` built by that clang22
from the llvm-project release it is built from (`components/clang22/llvm-project`: `<LLVM version>
<sha256 of llvm-project-<version>.src.tar.xz>`; it refuses a clang22 of another LLVM version), cached. It
exits when clang22's Linux archive ships a libc++ for Linux targets.

**Apple's clang is a declared deviation, never a default.** `/usr/bin/clang`, AppleClang, or a configure
that keeps `RequireAppleClang`, is allowed only where clang22 cannot do the job. Its comment names that
reason and the shared fix that would retire it, and INGREDIENTS.md declares it. The products that use it
today are leftovers from before this rule, queued to move, not exceptions to copy.

## The toolchain: one product, default target 10.9 x86_64

**With no target named, every host slice and every entry point yields 10.9 x86_64; building for the
host needs an explicit target.** Entry points are the cfgs, the built-in default triple, go.env, rust's
default target and swift's default, on Linux, a modern Mac and 10.9 alike. The built-in triple matches
the cfgs, so `--no-default-config` changes nothing about the target. **Revisit when** a family
consumer's main product is a modern-Mac binary.

**A merged toolchain's explicit target works with no extra flags on every host.**
`clang --target=arm64-apple-macos11` (and each family's equivalent) takes its floor and SDK from the
arch it names. Until clang-22 merges, shipyard still passes arm64 its own flags (`--no-default-config`,
`ld64.lld` and the 11.3 SDK's libc++ headers; see "SDK pinning"). On Apple Silicon "the
host" means arm64 at 11.0 with the 11.3 SDK, the family's arm64, never the running macOS with Xcode's
SDK. So a toolchain requires `sdk10-9` and `sdk11-3` on every host.

**Script-driven C/C++ builds take their target, floor and sysroot from `cc-env.sh --arch ARCH`.**

**One toolchain is one product.** No product, prefix, command, archive or preset is named for the host
it runs on. The merged product keeps the plain name's identity (`clang22`: its prefix, identifier,
feed, updater and standalone archive name). Its host Mach-O are fat: x86_64 at 10.9 with the 10.9 SDK,
arm64 at 11.0 with the 11.3 SDK, both configured with the same target set. The pkg's floor is the
x86_64 slice's, 10.9.5; no arm64 Mac runs below 11.0. Download size roughly doubles, accepted.

- **The merge.** Each host slice is built on its own, on Linux, and the slices are merged with
  `lipo-merge-tree.sh --require-archs "x86_64 arm64"`. Target payload (files that are not host Mach-O,
  and target libraries already fat) is laid down once; the merge refuses a non-Mach-O file that differs
  between slices, and that refusal is the proof the payloads agree.
- **The proofs a merge needs, before it ships:** a diff of the installed `bin/` between the two
  pkgs of the family's last release; a report of what the AArch64 backend costs the x86_64 slice in build time and size (a
  report, not a gate, unless it breaks the 6-hour job cap); and `build-equivalence.sh` comparing the
  merged x86_64 slice with the family's last 10.9-hosted release.
- **The pairs still registered** are listed in `scripts/retiring-cross-names` (see "Short names: the
  registry").

**A requirement can hold on one host arch only.** `stage_product.sh --requires-on-host
ARCH:SHORT[>=V]` (repeatable; ARCH is `x86_64` or `arm64`) is `--requires` for that arch: swift's
toolchain requires `swift-runtime` on x86_64, where 10.9 has none. The preinstall enforces it on any
target volume other than `/`; on `/`, `hw.optional.arm64` decides the host arch, never `uname -m`,
which Rosetta answers. A Linux install never takes a Mac host's requirement. SHORT may not also be a
plain `--requires`. Conformance check `requires-on-host` fails an ARCH other than those two, an
unregistered SHORT, or the product itself; a deviation can excuse it.

**Slimming thins only a product's host payload.** `mavergreen slim apply <product>`, run by every
postinstall on the boot volume and never fatally, strips the other host arch's slice from the programs
that run on this Mac and the libraries they load. It is on by default on an x86_64 Mac and off on
Apple Silicon; `mavergreen slim on|off|status` sets and shows it, and the setting survives updates.
`slim off` restores nothing: reinstall a slimmed product to get its other slices back. On an x86_64
Mac a thin arm64-only Mach-O file in the host payload is deleted outright, not thinned.

- **A product declares its host payload** with `stage_product.sh --slim-host GLOB` (repeatable;
  manifest array `slim-host`), and slim touches only files matching those globs. A product with none
  is never slimmed. A glob matches one path component at a time, as many components as it has: `*`
  and `?` never match `/`, and there is no `**`.
- **Target libraries are never slimmed**, including a library both host programs load and output
  links against (openssl's `lib/*.dylib`): such a product declares only its programs.
- **Slim never touches** a file inside a signed bundle, a hard-linked file, an archive, or a non-Mach-O
  file. It writes its marker, `var/mavergreen/slimmed/<product>`, before it changes anything. The postinstall
  never slims a volume other than `/`. An explicit `mavergreen --root VOL slim apply` does, using the
  running Mac's arch.
- **Conformance check `slim-host`** fails a product with fat Mach-O under `bin/` or `libexec/` that
  declares no `slim-host`; a deviation can excuse it.

**Revisit when** a product's host and target files share paths so that no glob separates them (the
slimming rule); GitHub changes macOS runner availability or pricing; a toolchain's slices cannot share
a target set; or storage limits bite on per-release pkgs.

## The build must also run natively ON 10.9

CI and day-to-day development happen on modern macOS, but a Mavergreen product's build must
generally still work **natively on a real Mavericks box**, with occasional deliberate exceptions. That
is not sentiment: a 10.9 build is the check that a Linux or modern-Mac build's inputs and assumptions are honest,
and it is how the family avoids depending on a runner it can never reproduce.

Practically, for anything a **native 10.9 build executes** — `versions.sh`, `version.sh`, the
`build/*.sh` chain, packaging:

- **POSIX `/bin/sh` only.** No bashisms; 10.9's `/bin/sh` is old.
- **Assume 10.9-vintage tools.** 10.9's `patch` is GNU patch 2.5.8 (a modern Mac's is BSD patch 2.0):
  both have `-F` fuzz and neither has `--merge`, and both leave a `.orig` beside a file a hunk reached
  at an offset unless given `-V none`. Do not assume GNU behaviour from coreutils flags — `sort -V` in
  particular is not something to rely on there.
- **No `python3`.** 10.9 ships Python 2 only.
- **No git, and none of Xcode's tools, unless the Command Line Tools are installed.** 10.9's own
  `/usr/bin/git`, `otool`, `lipo`, `nm`, `strings`, `ar`, `libtool`, `ranlib`, `install_name_tool`,
  `make` and `clang` are stubs that need them (Xcode 6.2's, which takes an Apple ID to download). A
  native build that must not need them fetches its sources with `fetch_pinned_source.sh`, and reads
  Mach-O with mavericks-clang-22's `llvm-otool`, `llvm-lipo`, `llvm-nm` and `llvm-strings` (the compat
  guard takes them as `OTOOL`, `LIPO`, `NM` and `STRINGS`). Opted in (`MAVERGREEN_OBJC_STRICT=1`), the guard's Objective-C analyzer is built on first use with the pinned mavericks-clang-22 package (fetched and verified, never installed) and Drydock's pinned, SHA-256-verified commit tarball, so a guarded native build needs neither git nor the Command Line Tools; a prerequisite it cannot fetch or verify makes the guard fail (exit 4), never skip. The OS itself has `curl` (7.30, TLS that
  reaches GitHub), `tar` (bsdtar 2.8.3, which reads `.tar.gz` and `.tar.xz`), `patch`, `shasum` and
  `python` 2.7.
- Otherwise prefer plain shell over anything that arrived with Homebrew.

Scripts that only ever run **in CI** (the conventions gate, release-notes generation, the publish path)
may use `python3`, `sort -V`, and modern tools freely — but say so, so the next person knows which side
of the line a script is on. When a script must work in both places, the 10.9 constraint wins.

## Build OUT of the source tree, onto fast local storage

**A family checkout may live on NFS, so never put a build directory under
`${sourceDir}`.** `~/Documents/code` is an NFS automount on the maintainer's
10.9 box; every `.o`, every link, and every test fixture written under the
source tree goes over the network.

Measured on macho-tools, same commit, same compiler, full configure + build:

| build directory | wall | CPU |
|---|---|---|
| local disk | **2.96s** | 88% |
| in-tree on NFS | **11.16s** | 25% |

User time was identical (1.78s vs 1.81s) — the entire 3.8x is I/O wait, which
is why the CPU figure collapses. It compounds: an agent-driven session runs
dozens of builds per task (one per commit, one per mutation test, one per
verification round), and the test suites compile fixtures and dylibs on every
run. This is the single cheapest speedup available to this family.

- **shipyard's shared hidden presets (`mavericks-x86_64` and `macos-arm64`) take the build root from
  the caller's `MAVERICKS_BUILD_ROOT` and derive their OWN `binaryDir` from it, keyed by
  `${sourceDirName}`:**
  ```json
  "binaryDir": "$env{MAVERICKS_BUILD_ROOT}/${sourceDirName}-x86_64"
  ```
  `mavericks-x86_64` is 10.9 x86_64 on any host; `macos-arm64` is 11.0 arm64 on Linux or a modern
  Mac. A consumer's presets are named `x86_64` and `arm64`, supply neither `MAVERICKS_BUILD_ROOT` nor
  `binaryDir`, and just inherit:
  ```json
  {"name": "x86_64", "inherits": "mavericks-x86_64"}
  ```
  `${sourceDirName}` is the name of the checkout directory, so it differs per
  checkout — this matters because shipyard itself has three checkouts in this tree
  at once, and a repo can be checked out under more than one path spelling. A
  `binaryDir` that did not vary by checkout would make two checkouts of the same
  repo share one `CMakeCache.txt`, and CMake would refuse to reconfigure either one
  ("does not match the source ... used to generate cache"). Leaving `binaryDir` out
  of the consumer's own preset also removes a per-repo chance to typo the path. Do
  NOT hardcode a developer's local path here, and do NOT use `${sourceDir}/build-*`
  — both put the build back inside the (possibly NFS) source tree.
- **`shipyard-cmake`, `shipyard-ctest`, `shipyard-cpack` and `build_universal.sh` default an unset or
  empty `MAVERICKS_BUILD_ROOT` to `$TMPDIR/mm-build`** (`/tmp` when `TMPDIR` is unset; GitHub's
  Linux runners leave it unset, so `install@v1` exports `TMPDIR` as `$RUNNER_TEMP` or `/tmp` there). An exported
  value wins. A bare `cmake --preset` with it unset puts `binaryDir` at `/<checkout>-x86_64`, and CMake
  creates that directory before the toolchain file runs. As a non-root user, CMake fails first ("Unable
  to (re)create the private pkgRedirects directory: /<checkout>-x86_64/..."). As root, the directory is
  created at `/` and the toolchain then refuses: `MAVERICKS_BUILD_ROOT is unset: set it, or configure
  through shipyard-cmake`. Either way, export `MAVERICKS_BUILD_ROOT` or use `shipyard-cmake`. Presets
  cannot express a default, so the launchers are the entry point that works everywhere.
- **The old preset names are gone, with no stand-ins.** A consumer still inheriting
  a preset shipyard removed on 2026-11-25 (`mavericks-native`, `mavericks-cross`) gets CMake's own "Could not find inherited preset" error;
  inherit `mavericks-x86_64`. `MAVERICKS_EXPECTED_MODE` is gone: defining it anywhere stops the
  configure, and a build directory from an older shipyard that cached it reconfigures with `--fresh`.
- **What else the unified toolchains removed or renamed (2026-11-25):**
  - `mavericks_require_expected_mode()` is removed. CMake stops with "Unknown CMake command"; delete the call.
  - `MAVERICKS_EXPECTED_MODE` is gone, as above; delete it.
  - The build mode's values are renamed: `native` is now `mavericks`, and `cross` is now `modern`
    (`mavericks_build_mode`, `MAVERICKS_MODE`, `mavericks_mode.sh`). A comparison against an old value
    fails nothing by itself; it is simply false everywhere, so compare against the new values.
  - The presets `mavericks-native` and `mavericks-cross` are now `mavericks-x86_64` and, for an arm64
    build, `macos-arm64`.

  Conventions check 41 refuses each of these by name.
- **A script-driven repo (no CMake presets) reads `$MAVERICKS_BUILD_ROOT` from the
  environment directly**, with the same `${TMPDIR}/mm-build` fallback if it is unset.
- **To move the build, export `MAVERICKS_BUILD_ROOT`, or repoint it in a gitignored
  `CMakeUserPresets.json`** that inherits and sets the variable:
  ```json
  {"version": 6,
   "configurePresets": [
     {"name": "x86_64-local", "inherits": "x86_64",
      "environment": {"MAVERICKS_BUILD_ROOT": "/private/tmp/build/$env{USER}"}}]}
  ```
  Preset names must be unique across both files, so a local preset takes a new
  name rather than shadowing the shared one.
- **Do not "fix" this with a symlink** at `${sourceDir}/build-x86_64`. It works
  — CMake writes through it and the objects land locally — but a `.gitignore`
  entry written as `build-x86_64/` (with the trailing slash) matches a
  DIRECTORY and NOT a symlink, so the link shows up as untracked and pollutes
  `git status` for everyone. Verified, not assumed.
- **`scripts/assert-tree-clean.sh` is what actually enforces this**, not the presets
  themselves. It asks only what the source tree looks like before and after a build —
  never how the build was run — so it holds for CMake, make, a shell script, or a
  build system nobody has invented yet. A check that named specific build mechanisms
  would exempt every new one by default; this one cannot be outgrown that way.

## Build equivalence: a 10.9 build ≡ a build elsewhere (core invariant)

The product must run on **10.9**, but **there is no 10.9 build runner in CI** — every project builds
on Linux or a modern Mac. So each project MUST establish that that build equals one made on 10.9, via
shipyard's facilities rather than trusting the runner:

- Build through the same preset (`mavericks-x86_64`) on every host, so a 10.9 build and a build
  elsewhere are one recipe against the same pinned 10.9 SDK and floor — not two divergent paths.
  `mavericks_build_mode` tells a script which host it is on (`mavericks` or `modern`), never which
  recipe to run.
- **Gate on the compat guard** (`mavericks_assert_binary_compatible`): fail the build if any shipped binary
  declares a floor above 10.9 or links a symbol 10.9 lacks. This is the in-CI equivalence proof — every
  project needs it (or an equivalent gate), since no 10.9 runner validates the output.
  - **Objective-C sends are measured, not listed (opt-in until every product is measured).** By default
    the guard's Objective-C check is a short selector list (`labelColor` and friends): it catches only what
    it names, and Codex 0.165.0 aborted on 10.9 on a send no list held. A repo opts in with
    `mavericks_assert_binary_compatible(<target> OBJC_STRICT)`, or `MAVERGREEN_OBJC_STRICT=1` for
    `assert_binary_compatible.sh`: the guard then runs the strict analyzer (`scripts/objc-compat.sh`, the pinned
    Drydock's `drydock-objc`) on each binary's x86_64 slice against that release's reference set
    (`scripts/objc-reference-dir.sh`), on a Mac and on x86_64 Linux alike (Drydock 0.7.0 on; the same binary
    gets a byte-identical report on either), and any send it finds
    unsupported or unresolved fails, and one it cannot examine fails as cannot-measure. A binary whose
    receivers need build evidence (a Rust objc2 binding, an Objective-C provider such as Recaulk's) passes it
    through `MAVERGREEN_OBJC_BUILD_EVIDENCE`, `MAVERGREEN_OBJC_PROVIDER_PREFIX` and
    `MAVERGREEN_OBJC_SOURCE_RECEIPT`. Schema-2 evidence keys each review to the files it cites, not to a
    revision: the build fills its symbols from the artifact with `scripts/objc-resolve.sh`, and the guard hashes
    the cited files under `MAVERGREEN_OBJC_SOURCE_ROOT` (the prepared tree, whose digest
    `scripts/objc-build-evidence.sh --tree-digest-only` prints), `MAVERGREEN_OBJC_CRATE_SOURCES` and
    `MAVERGREEN_OBJC_SDK_ROOT`, so a bump that leaves them unchanged keeps its review. `MAVERGREEN_OBJC_ROOT_KIND=volume` says
    `MAVERGREEN_OBJC_ROOT` is a staged volume as installed at `/` (default `tree`). Bytes the analyzer cannot decode
    are read from their objects when `MAVERGREEN_OBJC_LINK_MAP` (the map the evidence names) and
    `MAVERGREEN_OBJC_OBJECT_DIRS` (colon-separated directories of the placed archives) are set, and inlined sends
    resolve through the artifact's dSYM when `MAVERGREEN_OBJC_DSYM` names it. Opted in,
    `MAVERICKS_POST_10_9_SELECTORS` and `MAVERICKS_ALLOW_SELECTORS` fail when set (a selector string neither
    proves a send nor proves a guard), and a guarded send is excused only by a reviewed
    `- objc-api:<glob>: evidence=<file>#<record id> <reason>` deviation; not opted in, an analyzer knob fails
    rather than be ignored. The default flips once every family product's binaries have been measured, with
    today's findings grandfathered (maintainer, 2026-11-07).
  - **`MAVERICKS_REQUIRE_DEFINED_SYMBOLS` is product-specific — do NOT copy golang's blindly.** The guard
    already denies the common post-10.9 symbols (`_clock_gettime`, `_os_unfair_lock_*`, `_os_log*`, …) as
    *undefined imports* by default. `REQUIRE_DEFINED` is the opposite assertion — "this symbol MUST be
    **defined** in the binary" — and is meant ONLY for a product that deliberately *uses* a post-10.9 API
    and links a 10.9 backport shim that defines it: golang uses `clock_gettime` and ships
    macports-legacy-support, so it sets `REQUIRE_DEFINED='_clock_gettime'` to prove the shim got linked. A
    port that builds against the 10.9 SDK and takes the 10.9 fallback (most of them — e.g. openssh →
    `gettimeofday`) links **no** shim and must leave `REQUIRE_DEFINED` **empty**. Copying golang's value
    into such a repo makes the guard demand a shim that isn't there (every binary fails "required symbol
    not DEFINED"). Decide it from *your* build (do you link a legacy-support shim?), not from the template.
- Where a stronger proof fits, keep a **characterization reference**: commit a trusted 10.9-built artifact
  and compare the CI build against it (magic-trackpad2's kext characterization), and/or an emulated
  smoke on real 10.9 in the acceptance job (see "Acceptance on real 10.9").
- Back it with **out-of-band re-validation on real 10.9 hardware** before trusting a release.

## Where family-authored 10.9 back-fills live (headers + polyfill symbols)

When a build needs a 10.9-missing symbol or header that neither the 10.9 SDK **nor**
`macports-legacy-support` provides, someone has to hand-author the back-fill. MacPorts is an unmodified,
commit-pinned ingredient of Recaulk, and that is what keeps its bumps clean: our code lives beside it,
never inside it.

**The golang `REQUIRE_DEFINED='_clock_gettime'` pattern is NOT a precedent for putting our code in
MacPorts.** `clock_gettime` is defined by the **real upstream** macports-legacy-support, which genuinely
carries it -- golang just *links* it (now through Recaulk). Our *own* back-fill is a different thing
(upstream doesn't have it) and needs a different home. Three tiers, in order:

1. **Offer it to the real upstream** -- `github.com/macports/macports-legacy-support` (the MacPorts
   project). This is the only true "upstreaming"; if accepted it reaches the whole family through the
   normal Recaulk ingredient bump, zero family maintenance. Best for a genuinely-general C
   symbol back-fill.
2. **Recaulk** (`Mavergreen/recaulk`, `src/backfills/` or `src/overrides/`) -- the family's home for its
   **own** 10.9 back-fills, replacing `mavericks-compat`; a **self-upstream** product (`YYYYMMDD.N`, no
   `-mavericks`). The **default** home for anything ours that isn't yet, or won't be, upstream.
   Back-fills go into `librecaulk.a`, which every family product links plainly; overrides go only into
   `libRecaulkSystem.dylib`. Two rules, each enforced by a Recaulk test:
   - **Rule 1:** `librecaulk.a` defines no symbol the pinned 10.9 SDK's libraries already export; such code
     belongs in `src/overrides/`.
   - **Rule 2:** MacPorts and our code never define the same symbol (the link fails). When MacPorts gains
     a symbol we carry, ours is deleted.

   Every back-fill defers to the system's implementation when the running macOS has one, through a
   generated forwarding layer, so a back-fill source holds only the 10.9 implementation; header-inline
   functions and data symbols are not forwarded. A back-fill matches the real API's documented behaviour;
   a deviation is a bug. Recaulk builds with clang22 and the pinned SDK, and its Linux and native 10.9
   builds are byte-identical. clang-22 ships Recaulk, so Recaulk keeps its clang22 pin out of its declared
   state and its repackage trigger: a clang22 bump reaches Recaulk at its next release for another
   reason, and the two never release each other.
3. **Per-repo** -- a last resort, only for a genuinely repo-specific quirk (a header one product's build
   alone needs), recorded in that repo's `INGREDIENTS.md` as a baked-in input. Delete it when Recaulk
   gains the symbol.

**Do NOT** hand-carry a generically-useful back-fill as a private `.c`/header per repo, and **do NOT**
put a linked runtime symbol in `shipyard` (it holds build facilities -- CMake fns + scripts -- not
runtime back-fills).

## Renovate & automerge

A consumer's Renovate config is **`.github/renovate.json`**: `{"$schema", "extends":
["github>Mavergreen/shipyard"]}` plus your upstream manager and rules. The shared preset provides
`config:recommended` + `automerge: true`.

**That path, and no other.** Renovate itself accepts a config at the repo root, in `.github/`,
`.gitlab/` or as `.renovaterc*`, but the family uses exactly one:
- `MavericksShipyardConfig.cmake` scaffolds `.github/renovate.json` on every configure when it is
  absent (opt out with `-DMAVERICKS_NO_RENOVATE_SCAFFOLD=ON`). So a repo that keeps its config
  anywhere else, and configures through shipyard's CMake package, gets a second, preset-only config
  written beside it by its first build. That dirties the tree `assert-tree-clean.sh` checks, and
  Renovate reads only the first config it finds, so one of the two is silently dead.
- `check-family-conventions.sh` reads only `.github/renovate.json`. Checks 4, 4b and 13 never see
  a config kept at the root, so such a repo is exempt from them without anyone deciding it should
  be. The gate now enforces the location (check 26): a tracked Renovate config at any other
  path, with or without `.github/renovate.json` beside it, fails.

When you find a root `renovate.json`, move it (`git mv renovate.json .github/renovate.json`); do not
copy it.

**The `ignoreTests` policy (load-bearing):** the preset now defaults **`ignoreTests: false`** — automerge
waits for a green build. That only works if **your repo produces a CI status check on Renovate PRs**:

- Give `release.yml` a `pull_request: branches: [main]` trigger (or `push: branches: ['**']`) so the
  build runs on the bump PR. This is what Renovate's automerge waits on.
- **A green PR means merging it publishes** (2026-11-22). Every job the publish job depends on runs on the
  `pull_request` run too, macOS jobs such as `modern-smoke` included. Automerge waits only on the PR run, so a
  job skipped there can merge a bump whose push then fails on main and silently does not release, which defeats
  the reason Renovate PRs exist. macOS runner cost is managed by grouping bumps and cancelling superseded runs,
  not by thinning PR gates. Revisit if macOS queue waits stay above about 2 hours for a week.
- A repo with **no build to gate** must set `ignoreTests: true` locally (opt back into blind automerge)
  — this is the one legitimate use; shipyard itself does it.
- **Do not restate `ignoreTests: false` locally** — the preset sets it, and a local copy silently stops
  tracking the preset the day the preset changes. `check-family-conventions.sh` fails on it. Overriding
  with a *different* value (`true`, above) stays legal: that is a decision, not a duplicate.
- **For a green-gated PR to merge *promptly*, native auto-merge needs BOTH** (either alone is inert):
  1. the repo's **"Allow auto-merge"** enabled — off by GitHub default:
     `gh api -X PATCH repos/OWNER/REPO -f allow_auto_merge=true`; and
  2. **branch protection on `main` requiring the PR build check** — GitHub only *arms* auto-merge when a
     required check is pending. Set `strict:false` (no forced rebases) + `enforce_admins:false`
     (maintainers keep direct-push):
     ```sh
     printf '{"required_status_checks":{"strict":false,"contexts":["build"]},"enforce_admins":false,"required_pull_request_reviews":null,"restrictions":null}' \
       | gh api -X PUT repos/OWNER/REPO/branches/main/protection --input -
     ```
  The context is the build **job name** (`build`, `build-macos`, or a job's `name:` string) — read the exact string from a real check-run first
  (`gh api repos/OWNER/REPO/commits/main/check-runs --jq '[.check_runs[].name]|unique'`); a typo requires a
  check that never reports and **blocks every merge**. Without the required check, `allow_auto_merge` is
  inert and the PR merges only on Renovate's next scan (still gated, just not instant).

**These two settings are the only conventions the gate cannot check — audit them.**
`check-family-conventions.sh` reads a checkout, so every rule it enforces is file-shaped. "Allow
auto-merge" and branch protection are GitHub repo state, reachable only through the API, and no
`renovate.json` preset can set them. They drifted exactly that way: four repos created 2026-08-02 to
08-04 had neither, so their Renovate bumps never merged — signal-desktop's Signal 8.26.0 sat green
and unmerged for a month with nothing anywhere going red.

Run `sh scripts/audit-repo-settings.sh` (needs `gh`, and admin — reading branch protection is
admin-only, which is why this is not a CI gate). It prints both settings for every product repo and
exits non-zero when a green bump could not merge.

**Read the required context from a real check-run, never by analogy.** The context is the build job
name, and the right one is a job that runs *on pull requests*. shipyard's own release job is named
`build` but its workflow is push-only, so requiring `build` there would have blocked every PR
forever. Its PR-visible check is `ci.yml`'s gate job, `required (ci)`, which needs `linux` and
`package` (`sh scripts/required-checks.sh` prints it). Check first:
`gh api repos/OWNER/REPO/commits/main/check-runs --jq '[.check_runs[].name]|unique'`

**Every build ingredient must be able to auto-update — wire a customManager when the standard managers
don't reach it.** An ingredient nobody tracks goes stale silently and nothing reports it: swift-runtime
pinned `swift-toolchain` at `6.3.3-mavericks.1` while that repo shipped `.3`, for months, because
moving the pin meant a human fetching and pasting two SHA256s. `check-family-conventions.sh` fails an
`INGREDIENTS.md` row marked ❌ unless it says **untrackable**.

**A pinned hash is usually what blocks the bot.** A hash can only vouch for bytes someone has already
seen, so every bump needs a human to paste a new one — which is exactly the step automation cannot
take. Two ways out, both in use here:

- **Verify against upstream's own published `SHA256SUMS`** for the pinned release. That vouches for a
  version that does not exist yet, so Renovate only has to move the *ref*. container-tools does this
  for the golang toolchain; swift-runtime does it for the swift-toolchain build environment. Prefer
  this whenever the upstream is a Mavergreen repo — `publish-release.yml` regenerates
  `SHA256SUMS` over everything it attaches, so the file is always there. Fail if the asset is **not
  listed**, rather than passing an empty expectation to `shasum` — unverified must never look like a
  pass.
- **Verify by signature** where upstream publishes no checksums file: swift-toolchain checks the
  swift.org `.pkg` against its **signer identity**, which is stable across releases.

**Derive, never repeat, anything computable from a pin.** `SWIFT_TAG="swift-${SWIFT_VERSION}-RELEASE"`,
not a second literal — Renovate rewrites one line, and a repeated value left behind builds something
other than what the pin names. Both swift repos learned this the same way.

**Automerge policy: if it builds and passes, it ships** — patch, minor **and** major alike. The build
is the gate (`ignoreTests: false`), and breakage that gets through is fixed forward in a
`-mavericks.N+1` release, which costs less than a human reviewing every routine bump. Most repos
therefore need **no `packageRules` at all**.

**Restrict automerge only where a bad bump would BUILD FINE AND BE WRONG** — the case a green build
cannot catch — and say so in the rule's `description`. `check-family-conventions.sh` fails an
automerge rule with no description: unexplained, an exception is indistinguishable from drift.

The live example: swift-toolchain gates minor/major Swift bumps because `LLVM_BRANCH` is
`swift/release/<minor>` and must follow, which no regex can infer; left alone it builds the new Swift
against the old LLVM build support and succeeds. By contrast golang needs no exception — the Renovate
cap on `go-126` (`allowedVersions: "<1.27"`) already stops it, so a Go minor that needs a new line
never reaches this repo's automerge at all; it becomes a new repo (`golang-127`) instead.

**Manager rules** (what to track, not whether to automerge):

```json
"customManagers": [{
  "customType": "regex",
  "managerFilePatterns": ["/^UPSTREAM_VERSION$/"],
  "matchStrings": ["^(?<currentValue>.+?)\\s*$"],
  "depNameTemplate": "acme/foo",
  "datasourceTemplate": "github-tags",
  "extractVersionTemplate": "^v(?<version>.+)$"
}],
"packageRules": [
  {"matchDepNames": ["acme/foo"], "matchUpdateTypes": ["patch"], "automerge": true},
  {"matchDepNames": ["acme/foo"], "matchUpdateTypes": ["minor","major"], "automerge": false}
]
```

- Use **`managerFilePatterns`** (regex-delimited `"/^UPSTREAM_VERSION$/"`), not the deprecated `fileMatch`.
- Pick the datasource for how upstream ships: `github-tags` (+`extractVersionTemplate` to strip `v`),
  `golang-version`, `git-refs`/`currentDigest` for a raw commit, etc.
- Track the pin in a dedicated bare file (`UPSTREAM_VERSION` = `1.4.2`) matched whole-file, **or** an
  inline value carrying a marker comment (`… # some-marker`) when it lives in a shared file.
- **A pin on a sibling's `-mavericks.N` release needs versioning that compares N:**
  `"versioningTemplate": "regex:^(?<major>\\d+)\\.(?<minor>\\d+)\\.(?<patch>\\d+)-mavericks\\.(?<build>\\d+)$"`.
  Renovate's default versioning coerces the suffix away, so `.1` and `.4` compare **equal** and the bot
  proposes nothing — no PR, no error, and the Dashboard still lists the dep as tracked. swift-runtime's
  swift-toolchain pin sat at `6.3.3-mavericks.1` through `.2`, `.3` and `.4` this way, *after* its
  manager was wired. The golang consumers (container-tools, tailscale) do this; `check-family-conventions.sh` fails a manager whose
  captured pin ends in `-mavericks.N` without it.

**This customManager is the release trigger** — it's how the package auto-updates when upstream does:
Renovate bumps the pin → the green-gated build merges → the workflow cuts the release. Author it to fit how
upstream publishes; if no standard datasource fits (a versioned download URL, a components file), write a
custom regex manager + the closest datasource (`git-refs`, a `custom.regex` match) — container-tools tracks
a `components/*/version` file this way. **GitHub Actions pins** (`uses: …@vN`, including `shipyard/…@v1`)
need no custom config: Renovate's built-in github-actions manager updates them through the same green-gate +
patch-automerge — that's the intended auto-update for the workflow's actions.

## Contributor access: who may push to `main`

A green-gated `main` (above) changes what "giving someone access" means: **the Write role is not
direct-push to `main`.** A Write collaborator can push branches and open/merge PRs, but a *direct*
push to `main` is rejected — the required check is unmet and they are not exempt. Direct push is a
separate, deliberate grant. Decide per person:

- **Gated contributor (the default — use it for outside contributors).** Grant Write; they work
  branch → PR → green build → merge (auto-merge lands it once green). Their changes stay behind the
  build gate.
  ```sh
  gh api -X PUT repos/OWNER/REPO/collaborators/USER -f permission=push   # invite at Write
  ```
- **Direct-push contributor.** They must be **exempt from the required check**, and *how* depends on
  which protection `main` uses:
  - **Ruleset** (org- or repo-level; the tell is a push that reports *"bypassed rule violations"*):
    add them to the ruleset's **bypass list**. Least privilege: give the **Maintain** role a bypass
    entry with mode **Always**, then grant Maintain — not admin.
    ```sh
    gh api -X PUT repos/OWNER/REPO/collaborators/USER -f permission=maintain
    gh api orgs/ORG/rulesets --jq '.[] | "\(.id)\t\(.name)"'   # find the ruleset id (needs admin:org)
    gh api orgs/ORG/rulesets/<id> --jq '.bypass_actors'        # inspect the bypass list, then ADD a
    #   Maintain-role entry (mode Always) via Settings → Rules, or PATCH this ruleset's bypass_actors
    ```
  - **Classic branch protection** (`…/branches/main/protection` with `enforce_admins:false`, above):
    admins are already exempt, so granting **Admin** gives direct push — that is the "maintainers keep
    direct-push" this doc means.
- **Bypass mode is load-bearing:** **Always** = may push straight to `main`; **For pull requests only**
  = may only bypass a *PR merge*, never a raw push.
- **Org rulesets are org-wide:** editing the bypass list changes `main` across every `mavericks-*` repo
  unless the ruleset is scoped; use a repo-level ruleset for per-repo control.
- **The trade-off:** adding someone to bypass removes the build gate for *their own* direct commits —
  the protection you just built. Default to Write + PR; reserve bypass/admin for trusted maintainers.

## Product naming

Two registers, so the app reads as a recognizable "Mavericks ___" product while longer strings stay
natural (and, for a repackaged third-party product, nominative rather than co-branded):

- **App identity — "Mavericks Foo"** (brand-forward, discoverable, matches the `mavericks-foo` repo name).
  Use for: the `.app` bundle filename, `CFBundleName`/`CFBundleDisplayName`, the Sparkle updater
  `PRODUCT_NAME` (drives "A new version of ___ is available"), and the updater `CONFIRM_TITLE`.
- **Prose / longer strings — "Foo for Mavericks"** (descriptive; reads as "the real Foo, for the
  Mavericks OS"). Use for: the `.pkg` installer `--title`, the appcast `--channel-title`, README prose,
  and release notes.

**A line's display names carry its line version.** Prose: "Go 1.27 for Mavericks". The updater's
`CFBundleName` (`PRODUCT_NAME`): "Mavericks Go 1.27". Not gated.

"Mavericks" here is the **OS** (10.9), so "Mavericks Tailscale" = "the Mavericks build of Tailscale" —
which helps rather than hurts on the trademark front; keep the "unofficial community build, not affiliated
with <upstream>" disclaimer regardless. Where the product name is a third-party trademark used
nominatively (Tailscale), this is fine; where you can't use the upstream noun at all (Docker → "Container
Tools"), the descriptor already IS your name, so "Mavericks Container Tools" is simply your product line.

Never rename **functional identifiers** to match the display name: bundle IDs, executable names,
`launchd` labels, `hostinfo.SetPackage`/equivalent, internal helper bundles, and asset filenames stay
as they are. A Sparkle updater's functional identifiers are not chosen at all: its bundle id, app name,
update-check label and feed are derived from the product's registry line (see "Sparkle updater").
A `.app` name with a space is fine; quote the path in shell/plists.
What those identifiers must LOOK like — `dev.mavergreen.*`, and where a product may install — is
checked at package time: see "Install layout and identity" below. A product's registered **short
name** (`go126`, `openssh`, `shipyard`) is a third register, and a functional one: it names the
product's directory and is what people type to the `mavergreen` helper.

## Versioning

**Each product declares exactly one scheme, and its version is derived, never chosen.** INGREDIENTS.md's
`## Versioning` holds `- <scheme>`, or `- <short>: <scheme>` per product when products version
separately (golang's lines); `port` and `counter` may name their upstream file (`- <short>: port <file>`).
`sh "$SHIPYARD_SCRIPTS/release-version.sh" --product <short> --mode "$(sh "$SHIPYARD_SCRIPTS/release-mode.sh")"`
is the only source of a release's version: `release.yml` calls it once and passes the result to every
job. Two gates run `check-release-version.sh`, with the same `--mode`: `version-check`, an ubuntu
job that every macOS job and the publish job `needs:`, and `publish-release.yml` before any upload.
Each refuses a version that differs from the derived one, naming the mode it derived under and the
`--mode` to pass when the other mode derives the version given; a publishing run is also refused
without committed notes (see "Release notes"). A version chosen by hand, a check that runs only on
macOS, and a pushed tag as a trigger are what this forbids.

At package time, conformance holds the version to the declared scheme's shape (`versioning.sh --shape`;
the version is the tag, with or without its `v`): the scheme of each product the release's manifests
name, else any declared scheme. A repo with no `## Versioning` is held to `<upstream>-mavericks.N`.
A declared scheme needs no `- scheme:` deviation; one still excuses a version its scheme refuses.

| Scheme | Form | Deriver | What moves N or the date |
|---|---|---|---|
| `port` | `<upstream>-mavericks.N` | `version.sh` in the mode the release uses, via `release-version.sh` | N resets to 1 when the upstream moves; `auto` keeps the current N, `local` (a `local_release` dispatch) cuts max N+1 |
| `self-upstream-date` | `YYYYMMDD.N` | `self-upstream-version.sh` | the date is the UTC day own code last changed, never before the last tag's, and N restarts at 1 with it; an ingredient-only release, or own code last changed on or before the last tag's date, keeps the tag's date with N+1 |
| `semver` | `vX.Y.Z` or `X.Y.Z` | the newest semver tag, stepped | the step the version's notes declare in `kind` (see "Release notes") |
| `date-semver` | `v0.0.YYYYMMDD.N` (dimmit) | `self-upstream-version.sh --prefix v0.0.` | as `self-upstream-date` |
| `counter` | `vMAJOR.MINOR.N` (shipyard's `v1.0.N`) | the last tag's N+1 | N counts releases; MAJOR.MINOR move only by editing the upstream file |

- **A push that ships nothing does not publish.** When everything changed since the last release tag is
  top-level `*.md`, `tests/**`, `release-notes/**` or a `- self-upstream-exclude:<glob>` path,
  `check-release-version.sh --shipping` prints `no`: `version-check` passes `--publishing no` and skips
  publish (shipyard: and the major tag), while build and tests still run as feedback. The next shipping
  push releases it. `.github/` ships: a workflow is packaging, and shipyard's are consumed at `@v1`.
  Revisit if a tests-only fix to shipped behaviour waits too long for its release.
- **`counter`: two quick pushes can derive the same N.** Both runs see the same last tag; the later
  one is refused at publish (the tag exists), and the next shipping push releases both changes under
  the next N. Notes committed under the refused N must then be renamed to the N that push derives.
  Revisit if a refused run ever leaves a change unreleased after the next shipping push.
- A mislabeled published release is accepted as-is; the next version is whatever the deriver prints
  (container-tools continues at 20261025.20). No recovery rewrites history; no notes are back-filled.
  Revisit if a mislabel breaks a consumer's pin.
- No grandfather list: adoption is a flag-day wave (2026-11-25), and a repo not yet adopted cannot
  publish until it does. Revisit if a wave cannot finish the day it starts.
- Revisit when a product's versioning fits no declared scheme (add the scheme, never an exception), or
  when `kind` misclassifications mislead users about compatibility often enough to warrant a human gate
  for `major`.

**First decide: does this repo PORT an external upstream, or is it its OWN upstream?** The `-mavericks.N`
suffix means "our Nth repackage of *someone else's* thing." Most repos port an upstream and use the
`<upstream>-mavericks.N` machinery below (including date-versioned ports — `mavericks-ed25519`
`20221003-mavericks.N`, where `UPSTREAM_VERSION` is upstream's commit date but it is still repackaging
an upstream). A repo that is **its own upstream** — original
Mavergreen code, not a port (porthole, longboat, recaulk; container-tools, which bundles others'
components but whose product is its own code) — has no "repackage-of-someone-else" axis, so
it **drops the `-mavericks` suffix** and versions itself directly:

- **date-based `YYYYMMDD.N`** (porthole, longboat) — the family's date form but *without*
  `-mavericks`, precisely because it is not a port. The date is the UTC day the repo's own code last
  changed, never earlier than the last release tag's: a release carrying an own-code change takes
  that day and starts again at `.1`; an ingredient-only release keeps the date and takes `.N+1`. `.N`
  is never omitted. `$SHIPYARD_SCRIPTS/self-upstream-version.sh` derives it from git history
  (`fetch-depth: 0`). Own code is every path but `UPSTREAM_VERSION`, `components/*/version`,
  `ingredients/**`, `.github/**`, `tests/**`, `release-notes/**`, top-level `*.md`, each file
  `## Declared state` names, each ingredient pin (`ingredient-pins.sh`, below; a `path:KEY` pin file only
  where its diff moves literal `KEY=VALUE` lines alone), and each `## Conformance deviations` entry
  `- pin:<glob>: <reason>` or `- self-upstream-exclude:<glob>: <reason>` (a git pathspec glob: `*`
  stays in one directory, `**/` spans any). It sets the version only; publishing
  is unchanged — declared state or a `workflow_dispatch`, which is how own code ships on purpose.
  `UPSTREAM_VERSION` stays the declared `upstream` entry but is no longer read for the date: editing
  it changes the digest, so it cuts a release by itself, the other lever besides a dispatch. Under
  this rule a version says whether our code moved (container-tools shipped 37 releases
  as `20260727-mavericks.N`, 21 of them its own code, two of them breaking, all under one date);
- **semver `vX.Y.Z`** and dimmit's `v0.0.YYYYMMDD.N` (`date-semver`): see the table above.

Mechanics for a self-upstream repo: `UPSTREAM_VERSION` (if used) is the repo's OWN version, with no
Renovate datasource — nothing external to track. There is **no `resolve-version.sh`** (it hardcodes
`-mavericks.`), so `release.yml` takes its version from `release-version.sh` (`fetch-depth: 0`); a semver
release's step is the `kind` its notes declare (see "Release notes"). `VERSION` stays a gitignored build product; the family-conventions
gate still applies unchanged (committed `UPSTREAM_VERSION` + uncommitted `VERSION` passes it), and you
still publish via `publish-release.yml@v1`. **Everything below — the two bump axes, `resolve-version.sh`,
`build/version.sh`, the `-mavericks.N` suffix — is for the PORT case.**

**Two independent bump axes.** The **upstream component** moves when upstream releases: Renovate edits
`UPSTREAM_VERSION`, and `version.sh auto` cuts `<new>-mavericks.1` (N resets to 1). The **`-mavericks.N`
suffix** moves for a packaging-only re-release (recipe/patch/updater/CA change, upstream unchanged): via
`workflow_dispatch local_release=true`, which cuts N+1. Never hand-edit `VERSION` for either — it's computed.

- **`UPSTREAM_VERSION`** — committed, bare (`1.4.2`, no `v`), Renovate-edits it. Read by `build/lib.sh`'s
  `upstream_version()`.
- **`VERSION`** — `<upstream>-mavericks.N`, **a BUILD PRODUCT**: gitignored (`/VERSION`), written by
  `resolve-version.sh`, never committed. `check-family-conventions.sh` fails a *tracked* one. In CMake
  use `mavericks_resolve_version(MYVAR)` (from the package Config, so plain `find_package` is enough —
  no `include(Mavericks)` needed) rather than `file(STRINGS VERSION …)`, which only ever worked because
  four repos committed the file.
- **`scripts/resolve-version.sh [auto|local]`** — the one way to learn the version at build time. It
  reuses an existing `VERSION` so **every job in one run agrees**, and derives+writes one otherwise.
  An empty `VERSION` fails loudly: artifacts named `-mavericks.` with nothing in front look almost right.
- **`scripts/release-mode.sh`** — answers "is this run a repackage?" once, from the event. Every job
  that resolves a version must use it. container-tools built one `.pkg` from two jobs that disagreed —
  `build-macos` resolved `-mavericks.15`, `build-iso` resolved `.14`, same run, same commit — because
  a parallel job has no way to know a repackage is in progress. Making one job `needs:` the other fixes
  it by serialising builds that have no reason to wait; a shared decision does not.
- **Any job that resolves a version needs `fetch-depth: 0`** — N comes from the tags. Without them CI
  labels every build `-mavericks.1` and hides what it is really building.
- **Where the upstream comes from a pin rather than a committed file**, the repo has
  `build/derive-upstream-version.sh` or `scripts/derive-upstream-version.sh` writing `UPSTREAM_VERSION`
  (ed25519: the pinned commit's date; tailscale: upstream's own `VERSION.txt`; the swift repos: their
  `SWIFT_VERSION` pin). It must run **before anything configures CMake**.
- **`build/version.sh <auto|local>`** computes the full version + release decision (copy verbatim):
  `auto` → N=1/`RELEASE=yes` for a new upstream (no tag yet), else current N/`RELEASE=no`;
  `local` → N=max+1/`RELEASE=yes` (a packaging-only repackage). N resets to 1 whenever `UPSTREAM_VERSION`
  changes. Emits `FULL=`/`TAG=`/`RELEASE=` lines.
- Scripts derive `REPO_ROOT` themselves and source `lib.sh`; `versions.sh` reads `GO_VERSION`-equivalent
  from `UPSTREAM_VERSION` and falls back to `version.sh auto` when `VERSION` is absent (so a fresh checkout
  builds without a committed `VERSION`).
- **Repackage ownership can be declared by KEY, not just by path**: `own-upstream-paths:
  "pins.env:SWIFT_VERSION"`. Use it when a repo keeps its own-upstream pin and its ingredient pins in
  one file — declaring the whole file own-upstream skips every repackage, and declaring it not-own
  publishes twice (`-mavericks.1` from the push, `.2` from the dispatched repackage).
- **A test that encodes the upstream version MUST read it from `UPSTREAM_VERSION`, never hardcode** — a
  hardcoded version fails its own CI on the next Renovate bump and blocks the automerge.
- **When upstream ships several concurrently-supported lines** users want independently (Go minors,
  Node majors), each line is its own REPO — never a track folded into one `UPSTREAM_VERSION`, and
  never a `lines/` directory either. See the next section.

## Multiple upstream lines

Most ports carry ONE upstream and its users always want the latest — a single `UPSTREAM_VERSION` is
right, and this whole section does not apply. But some upstreams support **several lines at once**
that users legitimately pin to independently — Go minors (`1.26.x`, `1.27.x`), Node majors (`24.x`,
`26.x`), an LLVM release series. For those, **a line is a product, and a product is a repo.**

**`lines/<id>/` is the RETIRED shape.** golang, nodejs and clang have all migrated to one repo per
line (2026-09-22); no family repo carries `lines/` any more. `check-family-conventions.sh`'s check 7b
fails the build if one reappears.

**The shape.** A product whose line carries a version part is **lined**, and each line is a repo
named `<product>-<line version>`: `Mavergreen/golang-126`, `Mavergreen/clang-22`,
`Mavergreen/nodejs-24`. A product with no line version (`rust`) is not lined, so
it stays in its own repo (`Mavergreen/rust`). Several products may share a line's repo
(`clang-22` ships `clang22` and `libcxx22`). The line repo serves its line from the root:
`UPSTREAM_VERSION` and `patches/` live there, the line is *derived* from `UPSTREAM_VERSION`, never a
separate input, and Renovate caps the repo at the next line (`matchDepNames: ["go-126"]`,
`allowedVersions: "<1.27"`). A lined product's pkg identifier is `dev.mavergreen.<product>.<short
name>` (`product-name.sh check` enforces it), and its updater's bundle id, app, label and feed follow
from its registry line, so two lines never share one. Every feed is
`/releases/latest/download/<short name>.xml` on the line's own repo, whose newest release is always
that line's, so no line needs a fixed per-line feed release. Renaming a line repo is a flag-day step
and is asked for, never done in passing.

**The lines of one upstream share a group.** Each line repo stages with the same `--group` (`go`)
and its own `--line` (`126`, `127`). Every member always exports `<cmd>-<line>` (`go-126`,
`gofmt-127`); the bare names (`go`, `gofmt`) belong to the one member the group has **selected**.
The first member installed is selected; installing another never takes the selection, and neither
does upgrading one; `mavergreen select go go127` moves it. The mechanism is in "Install layout and
identity".

**Ports.** A product with several lines that carries changes or infrastructure every line needs
splits into `<product>-port` and `<product>-<line>` repos. The port is a self-upstream ingredient
product: semver, a source tarball + `SHA256SUMS` via `publish-release.yml`, no `.pkg`, no updater, no
short name. Lines pin it (`components/<product>-port/version`, verified against the port release's
`SHA256SUMS`, Renovate `github-releases`, `repackage-on-ingredient-bump`) — never a moving tag, since
it is baked into shipped artifacts. Line repos keep only what is genuinely per-line:
`UPSTREAM_VERSION`, patches that hook upstream files, workflows, Renovate, notes. Every carried
change is explained in the port's tracked `PORT.md` (what, why, the invariant, when to reconsider) —
a carried change whose reason lives only in gitignored docs gets quietly undone at the next port. A
single-line product keeps its port in its own repo; when it gains a second line, extract
`<product>-port` and rename the repo to `<product>-<line>`.

**How a new line gets noticed:** not by a watch file or a notification-only PR — golang tried one
and dropped it (2026-09-22). A capped repo structurally can't see past its own cap, so the signal
is a *consumer's* routine Renovate PR failing its build because it needs the next line (a tailscale
bump that needs Go 1.27, say). Across the ecosystem, that failure is signal enough to decide whether
a new line repo is warranted.

**Starting a new line.**
1. Fork the previous line's repo as `<product>-<line>` (`golang-127`).
2. Register its short names in shipyard's `scripts/product-names` with the new repo
   (`go127 dev.mavergreen.golang.go127 golang-127`), and push shipyard first:
   nothing packages, and no updater builds, for an unregistered name.
3. Set the Renovate cap to the next line.
4. Set the bootstrap cap, where the product has one.
5. `sh scripts/setup-family-repo.sh settle <product>-<line>` once `main` has its workflows: auto-merge,
   branch protection requiring each PR workflow's `required (<stem>)` gate, plus the conventions
   job where a caller exists (read from `main`'s tracked workflow files), and the rest of the family's
   settings.
6. Nothing to set for `SPARKLE_PRIVATE_KEY`: it is an org secret every public repo already sees (see
   Sparkle updater).
7. Get a README a human has read (`publish-release.yml` refuses a first release without one).
8. Pass `--line <tag prefix>` to `release-notes.sh` (`--line 1.27`, the prefix the tags carry).
9. Consumers move by hand, repo and short name, when one of their own bumps needs the line.

## Pushing is a request for CI feedback, not a save button

Since no branch push supersedes another (see `concurrency` below), **every push you make builds to
completion** across a family of macOS runners — and in the eight auto-cut repos a push to `main` may also
cut and publish a release. Pushing is therefore a decision, not a reflex.

- **Push when you want the answer**, not every time you have a commit. A series of commits is one push.
  Local commits cost nothing; a push costs runner minutes and everyone's feedback latency.
- **Look at what is already running first.** `gh run list --branch main --limit 5` (add `-R
  Mavergreen/<repo>` from elsewhere). Queuing another build behind three in-flight ones delays the
  answer you actually came for.
- **Before pushing to `main` in an auto-cut repo, know whether this push releases.** If `UPSTREAM_VERSION`
  has no release yet, it does.
- **Push straight to `main` by default.** A PR needs a specific reason (CI's verdict before a change
  can publish in an auto-cut repo, or a change someone else should see first); state it and ask the
  maintainer before opening one. Otherwise PRs come from Renovate, bots pushing to its branches, and
  outside contributors.
- **Propose a branch when only GitHub CI can prove the change.** Examples:
  - a `release.yml` or other workflow change;
  - a new job;
  - a job for the other kind of host (macOS-only work from a Linux box, or the reverse);
  - anything whose first real run is a release.

  Say so ("only CI can prove this; I propose branch `<name>`") and push there once the maintainer
  agrees. `main` stays green while CI finds what local runs can't. Once the branch is green, rebase it
  onto `main` and fast-forward; never a merge commit. Open a PR only when branch protection's
  required checks run on PRs alone, and ask the maintainer each time. longboat's phase 3 went straight
  to `main` and stayed red across three fix pushes, on a bash 3.2 parse error, gawk's `-v` escapes and
  `fsck_hfs` needing a device. None of those showed locally. (Maintainer, 2026-10-14: "this was the
  kind of work where I expected you to propose working on a branch so that testing the code in GitHub
  could happen without touching main until we were confident in it.")
- This is also why an empty "probe" commit is a real cost. Use one when you genuinely need to see CI
  behave; delete the branch after.

## Release workflow

Two release models — **pick by how you publish**:

- **Auto-cut on main** — a push to `main` whose upstream has no release yet cuts
  `<upstream>-mavericks.1` by itself. The publish decision lives in the build job
  (`steps.ver.outputs.release`). Use this when Renovate merging the bump should *itself* release.
- **Deliberate publish** — build and gate on every push/PR, but publish only from an explicit
  `workflow_dispatch`. Use this when a human decides when to cut, or the build is too heavy or too risky
  to release unattended.

**Which repo is which** (checked 2026-09-22; a repo's `release.yml` **`ver`/version step is the
authority, not its header comment** — a header can drift out of sync with what the step actually does,
as clang's did):

| auto-cut on a push to `main` | publishes only from a dispatch (or a legacy tag trigger) |
|---|---|
| golang, openssh, 1password, signal-desktop, swift, ed25519, clang, ca-certs | macho-tools, container-tools, tailscale, porthole, magic-trackpad2, recaulk |

tailscale's `release.yml` has no `push: branches:[main]` trigger at all — only tags and
`workflow_dispatch` — but a push to its `main` that moves `components/**` is still a release:
`release-on-bump.yml` dispatches it with
`upstream_release=true` the moment `components/tailscale/version` moves, so a new upstream still ships
automatically there; `repackage-on-ingredient-bump.yml` does the same for an ingredient-only bump.

If you cannot say from memory which column a repo is in, read its `release.yml` `ver`/version step
before you push to its `main` — in the left column, that push is a release.

**Shared shape (both models):**

- Three entry points: `push: branches:[main]`, `pull_request: branches:[main]` (the automerge gate),
  `workflow_dispatch` with a `local_release` boolean (repackage escape hatch). **A new repo adds no
  `tags:` trigger** — tags are retired as a release input; a `workflow_dispatch` covers every case a
  tag used to (`gh workflow run … --ref main`; any other ref builds but never publishes). Most existing product repos still carry a
  `push: tags: ['*-mavericks.*']` trigger (checked 2026-09-26); it is legacy, to be removed, not a
  pattern to copy.
- `checkout` with `fetch-depth: 0` (version.sh counts tags).
- A **`ver` step** (id `ver`) runs `version.sh auto|local`, then **forces `rel=no` unless this run is a
  push to `refs/heads/main` or an explicit `workflow_dispatch`** (so PRs and non-main-branch pushes never
  publish); writes `VERSION`; sets outputs `full`/`tag`/`release`.
- **The publish job calls shipyard's `publish-release.yml@v1`, which mints the tag itself** — no
  `git tag`/push, **no PAT**. A `GITHUB_TOKEN`-created tag can't retrigger the workflow, so no
  second-hop/loop. No other workflow creates, uploads to or edits a release (fleet's
  `only-shared-publisher`).
- **`concurrency` — a run that can publish is alone in its group and is cancelled by nothing.** Only a
  `pull_request` supersedes, keyed per ref so a force-push replaces its own predecessor. Everything else —
  a branch push, a `*-mavericks.*` tag, a `workflow_dispatch` — is keyed on `github.run_id`, which puts it
  in a group of one: never queued, never evicted, never cancelled.
  ```yaml
  concurrency:
    group: >-
      release-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}
    cancel-in-progress: ${{ github.event_name == 'pull_request' }}
  ```
  **`cancel-in-progress: false` was never the protection it looked like.** It protects the run that is
  EXECUTING and not one that is QUEUED: GitHub keeps only the newest pending run per group and cancels the
  rest. So the old shape — one shared group, `cancel-in-progress: false`, sold as a version-bump lock —
  silently discarded runs. mavericks-golang lost one on 2026-09-09, 13 seconds after the run that evicted
  it. Reproduced deliberately with a throwaway probe: two same-SHA dispatches merely queue, and the *third*
  cancels the queued one while `cancel-in-progress` evaluates to `false`. A lock that only holds for two is
  not a lock.
- **Nothing replaced that lock, and nothing needed to.** Two dispatches can now compute the same
  `-mavericks.(N+1)`; both build, and shipyard's `publish-release.yml` refuses the loser at publish time
  with a message naming the tag. A wasted build with a red X beats a release that silently never happened.
  The version is baked into the pkg's version, the pkg filename and the appcast's `<sparkle:version>`,
  so a collision must **rebuild** — re-dispatch — and must never be relabeled.
- **Why branch pushes do not supersede, even though superseding would be cheaper.** In every repo in the table's left
  column (and tailscale, via its bump dispatchers) a push to `main` can publish. Concurrency is resolved when a run is queued,
  long before the `ver` step decides whether this one releases, so "cancel the build but not the publish"
  is not expressible — cancelling the run cancels the publish job with it. Worst case that leaves a
  half-uploaded release whose tag is already taken, which the publish guard then refuses to re-cut. Paying
  for every main build is the cheaper mistake. fleet's `release-concurrency` enforces both
  halves: the group must be keyed on `github.run_id`, and `cancel-in-progress` must name
  `pull_request`. Either one alone lets the old shape back in — it mentions `github.event_name`, so a
  gate that only asks "does the group distinguish events?" waves it straight through.
- Sign/appcast and publish steps gate on `steps.ver.outputs.release == 'yes'`. Fork PRs never touch
  `SPARKLE_PRIVATE_KEY` (they resolve `release=no`).
- Build jobs run on Linux (`ubuntu-latest`); a macOS job (below) uses `macos-26` (fallback
  `macos-15`); `actions/*@v7` on new repos.

### A release builds on Linux; macOS keeps only the late modern-smoke

**Preparing any release includes moving its build to Linux-hosted runners.** The pkg, its payload
and every slice are built on Linux through shipyard (clang22, stevedore, `pkg_read.sh`), whatever the
release is for. Only a late `modern-smoke` job, the arm64 and Apple Silicon proof (check 37), stays
on macOS.

**A macOS job in a release needs a named blocker:** a grandfathered `macos-runner` line in
`scripts/conventions-grandfathered` with its QUEUE item, or an INGREDIENTS.md
`- macos-runner:<workflow file>:<job>: <reason, exit>` deviation whose exit says what lets it leave
(fleet's `macos-runner-declared`). A job with neither fails the gate; a blocker with no exit is a permanent one.

**Pure-Go arm64 slices are proven on Linux; modern-smoke stays for everything else.** An arm64 slice
whose install path `- arm64-pure-go:<install-path glob>: <who runs it on Apple Silicon, and why>`
covers needs no `modern-smoke` job (check 37): `check-artifact-conformance.sh` proves it statically
from the pkg instead, reading each covered slice with `scripts/macho-pure-go.py` (python3, never
`codesign`). The slice must be a Go binary whose build info records `CGO_ENABLED=0`, linked by Go's own
linker (no `-linkmode=external`, no tool in `LC_BUILD_VERSION`); load only what Go's runtime loads
without cgo (`/usr/lib/libSystem.B.dylib`, `/usr/lib/libresolv.9.dylib`, and the CoreFoundation and
Security frameworks `crypto/x509` loads); carry an `LC_BUILD_VERSION` for macOS at the arm64 floor
(above it only where an `sdk-pin` deviation already excuses the path, never below it); sit beside an
x86_64 slice in the same fat file; and carry an ad-hoc SHA-256 CodeDirectory whose every page hash,
recomputed up to its `codeLimit`, matches. Any finding fails the release, naming what failed; the fix
is to drop the declaration and run `modern-smoke`. A repo whose only arm64 declarations are
`arm64-pure-go` and that still has a `modern-smoke` job fails check 37, since the job proves nothing
conformance has not. Anything with cgo, C, Swift or other non-Go code keeps `- arm64:<glob>` and the
job. **What is lost:** nothing shows that macOS actually launches the binary: a Go runtime bug on new
macOS, a loader or Gatekeeper change, or a signature macOS rejects for a reason this reader does not
model ships unseen. The maintainer chose static only, with no periodic real launch (2026-11-24).
**Revisit when** any family release is found not launching on Apple Silicon: that product goes back to
`- arm64:` and `modern-smoke`, and this rule needs a real launch beside the static proof.

**A test that needs a Darwin kernel or userland, but not modern macOS, runs in a mavericks-vm 10.9
guest on Linux** (see "Acceptance on real 10.9"), not on a macOS runner: `flock`, process groups,
`sun_path`, bash 3.2 and BSD tools are all 10.9's too.

**Why:** macOS runners are the family's scarcest resource and its release bottleneck, and Linux, a
modern Mac and 10.9 are equally first-class build hosts, so a build that needs macOS is a defect in
the build, not a property of the product. **Revisit when** a product's build cannot run on Linux even
in principle: it declares that as its `macos-runner` deviation, with the reason, and this rule names
the exception.

**Book macOS runner time with the shipyard session first.** A session asks the shipyard session (the
family's coordinator) before anything that starts a `macos-*` job: a push to a branch or to `main` whose
workflows run one, a workflow dispatch, or a re-run. It names the repo, the commit, the jobs and their
expected minutes, and waits for "go now" or "go after X". A release that a merged ingredient bump starts on
its own is booked along with that merge. Linux jobs, and 10.9 guest jobs on Linux runners, need no booking.
GitHub's hosted macOS capacity runs out on busy days; when it cancels a job for capacity, the session
reports to the shipyard session and does not re-dispatch on its own. **Revisit when** the family has its
own macOS runners, or GitHub's hosted capacity stops running out.

### Linux gate first

**Every macOS job has a Linux job in its `needs:`** (fleet's `macos-needs-linux-first`), directly or through another job. That
Linux gate runs everything host-agnostic that can fail cheaply, before any macOS runner starts: the
run's version and publish decision, the release notes (`release-notes.sh`, which runs
`check-release-sentence.sh` on each sentence and `check-release-notes.sh` on the body),
`check-ingredient-pins.sh`, and the family conventions. A repo whose `ver` step and notes still run
inside its macOS `build` moves them into a Linux `ver` job, the shape cmake, golang and most of the
family already use, and hands their outputs on:

```yaml
  ver:
    runs-on: ubuntu-latest
    outputs:
      version: ${{ steps.ver.outputs.full }}
      publish: ${{ steps.ver.outputs.release }}
    steps:
      - uses: actions/checkout@v7
        with: { fetch-depth: 0, persist-credentials: false }
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - id: ver
        run: <the repo's version + publish decision, as before>
      - run: |
          sh "$SHIPYARD_SCRIPTS/release-notes.sh" --tag "${{ steps.ver.outputs.full }}" \
            --version "${{ steps.ver.outputs.full }}" --product <Product> --min-os 10.9.5 \
            --out "$RUNNER_TEMP/RELEASE_NOTES.md"
      - run: sh "$SHIPYARD_SCRIPTS/check-ingredient-pins.sh"
  conventions:
    uses: Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1
  build:
    needs: [ver, conventions]
    runs-on: macos-26
```

A call to a shipyard reusable workflow counts as a Linux job, so `needs: [conventions]` alone passes
the check; it does not run the notes, which is the failure the rule was written for, so a release
workflow needs both. The macOS build still writes the notes it ships; the `ver` job's copy only proves
they generate. **Why:** macfuse's release dispatch spent 3 macOS minutes failing only on a release-note
sentence's word count, and recaulk's runs failed in Linux-checkable steps, on the same day
(2026-11-24). **What it costs:** one more Linux job, and a few seconds of latency before the macOS job
queues. **Revisit when** GitHub changes macOS runner availability or pricing, or the family's last
macOS job leaves.

### A Rust product builds on Linux

**A Rust product's 10.9 binary is built by cargo on `ubuntu-latest`, with the environment
`cargo-env.sh` prints.** It names the pinned Mavergreen/rust (`fetch_rust.sh components/rust`: an
installed `/usr/local/mavergreen/rust` at the pin, else the release's `rust-<pin>-linux-x86_64.tar.gz`,
verified and unpacked into `~/.cache/mavergreen-rust`, no root needed), shipyard's pinned clang22
(`fetch_clang22.sh`) and the 10.9 SDK (`fetch_sdk.sh`). On Linux the rust's `rustc` wrapper adds the
10.9 floor and hands `SDKROOT` to the link as `-isysroot`; clang22's `clang.cfg` links Recaulk, so the binary
defines `_clock_gettime` and `_CCRandomGenerateBytes` itself. The build job:

```yaml
  build:
    runs-on: ubuntu-latest
    timeout-minutes: 60
    steps:
      - uses: actions/checkout@v7
        with: { fetch-depth: 0, persist-credentials: false }
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - name: Build out of tree
        run: echo "MAVERICKS_BUILD_ROOT=$RUNNER_TEMP/mm-build" >> "$GITHUB_ENV"
      - name: The 10.9 cargo environment (pinned rust, clang22, SDK)
        run: sh "$SHIPYARD_SCRIPTS/cargo-env.sh" components/rust >> "$GITHUB_ENV"
      - name: Build and gate
        run: sh build/build.sh
      - name: Package
        run: sh build/package.sh
      # ... tests, notes, feed, artifact conformance and upload, unchanged ...
```

`build.sh` runs `"$CARGO" build --release --locked`: `CARGO_BUILD_TARGET` is `x86_64-apple-darwin`, so
the binary lands in `$CARGO_TARGET_DIR/x86_64-apple-darwin/release/`. Anything that must **run** at
build time (man pages, completions) comes from a second, host build with
`--target x86_64-unknown-linux-gnu`, as Apple Silicon already does. No product sets `RUSTFLAGS`,
`CC` or `CXX`: the target-specific `CC_x86_64_apple_darwin`, `CXX_…`, `AR_…` and `RANLIB_…` keep the
host's build scripts and proc macros on the host's `cc`. Never pass `products: rust@…` to install@v1
for this: the rust archive carries no manifest, so it fetches the 200 MB pkg only to read one.

| On a Mac | On Linux |
|---|---|
| `pkgutil --expand` + `tar` of a toolchain pkg (`build/fetch-rust.sh`) | `fetch_rust.sh`, `fetch_product_pkg.sh`, `pkg_read.sh` |
| `plutil`, `PlistBuddy` | `stevedore plist get`, `pkg_read.sh plist` |
| `otool`, `lipo`, `nm`, `ar`, `strip`, `install_name_tool` | `$OTOOL`, `$LIPO`, `$NM`, `$AR`, `$STRIP`, `$INSTALL_NAME_TOOL` (clang22's `llvm-*`, which `cargo-env.sh` sets) |
| `ditto`, `pkgbuild`, `productbuild` | `stage_product.sh`, `build_component_pkg.sh`, `set_install_floor.sh` |
| the updater from `/usr/bin/clang` and RequireAppleClang | `build_updater.sh ... --clang22-pin "$SHIPYARD_SCRIPTS/../components/clang22" --arch x86_64` |
| `codesign` | nothing: a 10.9 x86_64 binary needs no signature |

**A Linux job that runs out of memory adds swap and builds on `/mnt`** (recommended, for a big Rust
build on `ubuntu-latest` especially). After a step that removes what the runner preinstalls and the
build does not use, it adds 8 GB of swap on `/mnt` at a path of its own (the image may already run a
swapfile at `/mnt/swapfile`) and puts the build root there, in place of the "Build out of tree" step:

```yaml
      - name: Swap and build root on /mnt
        run: |
          sudo fallocate -l 8G /mnt/mavergreen-swap && sudo chmod 600 /mnt/mavergreen-swap
          sudo mkswap /mnt/mavergreen-swap && sudo swapon /mnt/mavergreen-swap
          sudo mkdir -p /mnt/mm-build && sudo chown "$(id -u):$(id -g)" /mnt/mm-build
          echo "MAVERICKS_BUILD_ROOT=/mnt/mm-build" >> "$GITHUB_ENV"
```

**Revisit when** GitHub's Linux runners have enough memory for the family's largest Rust build, a
shared shipyard action replaces this recipe, or a family workflow proves a different recipe.

Off macOS, shipyard's own Mach-O readers default to clang22's `llvm-*` even with none of those
variables set, and never to the host's GNU `ar` or `nm`, which cannot read Mach-O and mangle Darwin
archives whose members share a name. `cargo-env.sh --arch arm64` is the arm64 entry point ("arm64 is
built on Linux", below); it waits on rust shipping the aarch64 standard library.

**Why:** the rust release ships a Linux-hosted toolchain that targets 10.9, so a Rust product's
macOS runner bought nothing a Linux one cannot do. ripgrep 16.0.0 built this way passes the compat
guard and artifact conformance and runs on 10.9.5 (2026-11-24). **What it costs:** the Linux binary
loads only the dylibs it uses (`clang.cfg` passes `-dead_strip_dylibs`), where the macOS-built one
also loaded CoreFoundation, Security and the rest, so the two builds are not byte-for-byte alike.
**Revisit when** the rust release's Linux archive carries its manifest (install@v1's `products:`
becomes the cheaper path), or a crate's build script needs a Mac at build time.

### arm64 is built on Linux

**An arm64 slice is built on Linux, never on a macOS runner without a named blocker.** Three entries
produce it; on Linux all use clang22 and `ld64.lld` against the pinned 11.3 SDK at deployment target 11.0 (on a modern Mac the `macos-arm64` preset uses Apple clang):
the hidden `macos-arm64` preset (a product's preset inherits it as `arm64`, binary directory
`$env{MAVERICKS_BUILD_ROOT}/${sourceDirName}-arm64`), `scripts/build_universal.sh --source DIR --out DIR
[--x86_64-preset NAME] [--arm64-preset NAME]` (each arch built with its preset, merged by
`lipo-merge-tree.sh --require-archs "x86_64 arm64"`; it refuses a non-Mach-O file that differs between
the arches and an existing `--out`), and `cargo-env.sh --arch arm64` (target-scoped `aarch64_apple_darwin`
variables, the 11.3 SDK, `MACOSX_DEPLOYMENT_TARGET=11.0`, `CARGO_BUILD_TARGET`, never a global
`SDKROOT`; it refuses a rust with no `lib/rustlib/aarch64-apple-darwin`). Rust arm64 waits on rust
shipping the aarch64 standard library: the released pin has none, so that path is unproven end to end.
A bare `cmake --preset` with `MAVERICKS_BUILD_ROOT` unset fails: as non-root, CMake cannot create
`/<checkout>-<arch>`; as root, the toolchain refuses after CMake creates it. `shipyard-cmake` is the entry
point that works everywhere (see "Build OUT of the source tree").

**arm64 must not link `/usr/lib/libc++.1.dylib` with mismatched headers.** Linux arm64 C and Objective-C
compile with clang22 and `--no-default-config`; C++ and Objective-C++ also get `-nostdinc++ -isystem
<SDK>/usr/include/c++/v1`, the 11.3 SDK's own libc++ 12 headers, which match the SDK's
`/usr/lib/libc++.1.dylib` that 11.0 ships. An API beyond that floor then fails at compile time through
the SDK's availability annotations (proven with `std::atomic::wait`) instead of at launch with a missing
symbol. clang22's newer libc++ headers would compile and then break on 11.0.

**Where it is smoked.** Pure-Go arm64 is proven statically, with no macOS ("Pure-Go arm64 slices are
proven on Linux"). Every other arm64 slice keeps one late `modern-smoke` on a macOS arm64 runner, which
fleet's `macos-job-gated` gates to publishing runs only. Its `macos-runner-declared` keeps pushing build jobs to Linux: an arm64 build on
macOS needs a named blocker.

**Why:** the family's own toolchain targets arm64 from Linux, so the macOS runner bought only the
launch, and that is the smoke's job. A scarce runner is spent once per release instead of once per
build. **What it costs:** a Linux build is not proven to match a Mac build bit for bit; the smoke is the
backstop. Fetch scripts also stamp a verified unpacked pin (`.mavergreen-tree-verified`, keyed on the pin
sha256 plus the tree's identity) and trust it afterwards, which took a Linux three-language configure
from 57-74 s to 3-4 s. **Revisit when** GitHub changes macOS arm64 runner availability or pricing;
clang22 gains a 10.9-hosted AArch64 backend (the universal toolchain has shipped); or a Linux-built
arm64 binary fails `modern-smoke` in a way a Mac build would not have.

### Smoke only in a publishing run

**`modern-smoke` runs only when the run will publish** (fleet's `macos-job-gated`): a release dispatch, a
repackage-on-ingredient-bump dispatch, a reconcile run, or a push to `main` that `version.sh` says
releases. Pushes that do not release, PRs and branch runs skip it. "Will publish" is decided once, in
the `ver` step, and read as an output; modern-smoke's `if:` repeats the publish job's term, never a
condition of its own:

```yaml
  modern-smoke:
    needs: [ver, build]
    if: needs.ver.outputs.publish == 'yes'
    runs-on: macos-26
  publish:
    needs: [ver, build, modern-smoke, <10.9 acceptance>, scan]
    if: needs.ver.outputs.publish == 'yes'
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
```

(`needs.build.outputs.publish == 'yes'` where `build` still decides; every extra term of publish's `if:`,
such as recaulk's `&& github.ref == 'refs/heads/main'`, goes on modern-smoke's too.) A skipped modern-smoke passes the
`required` gate, and publish is skipped by the same term, so nothing ships unsmoked. **Why:** an
ingredient-PR merge spent two macOS builds, the push run and repackage's dispatch, though only the
dispatch publishes. **What is lost:** a PR no longer shows its arm64 slice running; the first run that
does is the release itself, which then fails before publish rather than after merge. **macOS build
jobs are not gated the same way:** where `build` itself runs on macOS it is the run's only build, and
a PR's build is the automerge gate's evidence, so skipping it would merge unbuilt changes. A build
that has moved to Linux needs no gating; fleet's `macos-runner-declared` drives the rest there. **Revisit when** GitHub
changes macOS runner availability or pricing, or a release fails modern-smoke on something a PR run
would have caught a day earlier.

### Skip a build of a tree that is already green

**A run that will not publish skips its build jobs when an earlier run of the same tree is already
green; a publishing run always builds.** The `same-tree` action, called in the `version` job after
`install@v1`, stamps the run `same-tree.<tree>.<workflow blob>.<shipyard version>`. A push or PR run
that concluded success, carries that stamp and has every required job green is reused; a run that
builds leaves the stamp as an artifact. Any doubt, an API error included, builds.

```yaml
  version:
    permissions: { contents: read, actions: read }
    outputs:
      reuse: ${{ steps.same-tree.outputs.reuse }}
    steps:
      - uses: actions/checkout@v7
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      # ... the step with id: ver that sets outputs.publish (true/false or yes/no) ...
      - id: same-tree
        uses: Mavergreen/shipyard/.github/actions/same-tree@v1
        with:
          publish: ${{ steps.ver.outputs.publish }}
          require-jobs: |
            build-cross
            build (x86_64)
  build:
    needs: version
    if: ${{ needs.version.outputs.reuse == '' }}
```

The `same-tree` step runs after `actions/checkout` (the tree must be checked out, full history is not
needed; without a checkout the stamp is empty and nothing ever skips) and after the step that sets the publish
decision. It takes that step's raw `publish` output and looks for a green run only when it is exactly
`false` or `no`; `true`, `yes`, empty or anything else builds. The build jobs' new `if:` is ANDed with any
condition they already have. A job-level `permissions:` block replaces the workflow-level one, so keep
whatever else the `version` job needs beside `actions: read`.

**Forcing a build:** any `publish` value other than exactly `false` or `no` builds, so pass a forcing
value in front of the real one:
`publish: ${{ (github.event_name == 'schedule' || inputs.full-build) && 'build' || steps.ver.outputs.publish }}`.
A scheduled run should force a build like this, so main's caches stay fresh.

`require-jobs` is one exact job name per line; a matrix job is spelled as the jobs API shows it, such as
`build (x86_64)`, and a reusable-workflow job is named `caller / callee` there. List your build jobs. A gate
job that `needs:` a skipped build (the family `required` gate) uses `!cancelled()` and treats `skipped` as
success; a collect or publish job never treats a skipped build as success. **What is lost:** main's caches
refresh only on building runs. **Limits:** the run and job lists are not paginated past 100, so a huge
matrix fails safe by building; an empty `require-jobs` never skips; the match cannot see what lives outside
the tree (a newer runner image, toolchain releases fetched at build time), which is accepted because the run
does not publish. **Revisit when** a skipped run hides a failure that a full main build would have caught, or
when codex's #20 (the build-twice proof) lands: then reconsider reusing a branch run's artifacts for the
publish itself.

### A release is a declared state, not an event

A release is the realisation of a declared state, not the side effect of an event. The design spec
was a superpowers working file and is not tracked; this section is its durable form. It changes what "should this push
publish" means: not "did something happen" but "does a release already carry this exact state" —
which is why publishing is idempotent rather than triggered.

**The declared state EXCLUDES the source tree.** That is what makes "a push causes CI feedback and
almost never a release" a *property of the design* rather than a rule somebody has to remember: an
ordinary commit moves no declared input, so it renders the same digest and publishes nothing.

- **A product declares its state in a `## Declared state` section of `INGREDIENTS.md`**:
  `- <name>: <path>` or `- <name>: <path>:<KEY>`, one entry per line, names **canonical** so renaming
  a pin file can't move the digest. Whether one entry is named `upstream` follows `## Versioning`
  (QUEUE 232: only a port has an external upstream). A **port** must declare it, the upstream version
  file it wraps. **semver** must not: its version is the newest tag stepped by `release-notes/next/kind`,
  so a declared file would lie; its entries are only the ingredient pins, and `release-needed.sh
  --own-code` sees the code. **counter**, **self-upstream-date** and **date-semver** may declare the
  line file they commit (packer keeps `UPSTREAM_VERSION`). A repo with no `## Versioning` must declare one.
  **A declared `upstream` must name the very file `version.sh` reads**, i.e. `${MAVERICKS_UPSTREAM_FILE:-UPSTREAM_VERSION}`,
  and `release-state.sh` **exits 2 naming both paths** when it does not. Otherwise a product could
  track one file for its digest while the version came from another, and then publish `N+1` of the
  *previous* upstream carrying the new upstream's contents. So a product whose upstream is not
  `UPSTREAM_VERSION` — container-tools and tailscale (`components/<name>/version`) — must set
  `$MAVERICKS_UPSTREAM_FILE` in **both** places it renders
  state: wherever it calls `version.sh`, *and* wherever it calls `release-state.sh` (in `release.yml`,
  and via `reconcile.yml`'s `upstream-file` input, which sets it for that workflow's state step).
  Setting it in only one is the drift the check exists to catch.
  **One exception: a derived pin.** A repo whose upstream is DERIVED from a committed pin —
  ca-certs' `NSS_TAG`, ed25519's `UPSTREAM_COMMIT` — commits the pin, not `version.sh`'s input, so
  `upstream` may name that pin file even though it differs from `${MAVERICKS_UPSTREAM_FILE:-UPSTREAM_VERSION}`,
  **but only when `build/derive-upstream-version.sh` is tracked and its own text names BOTH files** —
  the pin it reads and the file it writes. `release-state.sh` reads that script's tracked text (at
  `--ref`, from that revision's tree, never the working tree's) to check this; if the script is
  missing, or exists but never mentions the declared pin, it refuses exactly as it would for any
  other mismatch. The no-drift property still holds because the version and the digest come from the
  *same* pin, one hop apart: `derive-upstream-version.sh` turns the pin into `version.sh`'s input, so
  a change to the pin moves both the version and the digest together, and a product can no longer
  track one file for its digest while the version comes from an unrelated one.
  **One list**: this section is authoritative for release identity, and is deliberately a SUBSET of
  the file's prose table above it, which documents everything baked in — including things that must
  never cut a release (bats; an SDK pinned by hash that will never move). `scripts/declared-state.sh`
  parses it and documents the grammar. Inside the section, un-bulleted prose is ignored — and so is a
  dash-line with no colon, skipped by that same rule. But a dash-line that DOES contain a colon is
  parsed as an entry, the text before the colon its name and the rest its path: if the name doesn't
  look canonical, the parser rejects it and `release-state.sh` fails loudly, naming the entry; if the
  name looks canonical but the "path" resolves to nothing, `release-state.sh` still fails loudly,
  naming the file it couldn't read. The failure mode that matters is the one that ISN'T loud: if the
  text after the colon happens to name a file that exists, the digest silently gains an entry nobody
  intended. So explanatory text in this section must never start with a dash — not because a dash
  always reads as an entry, but because when it does, the failure can be the silent kind this whole
  design exists to prevent.
- **`sh "$SHIPYARD_SCRIPTS/release-state.sh" [--root DIR] [--ref REV] [--render]` renders the
  declaration canonically and hashes it** → `v1:sha256:<hex>` (`--render` prints the canonical bytes
  instead, for debugging and the golden test). `release-state-record.sh --notes-file dist/RELEASE_NOTES.md
  --digest "$(...)"` writes `Mavergreen-State: v1:sha256:<hex>` into the notes file **before
  `sign_and_appcast.sh` runs — never at publish time.** That one file is rendered into both the
  Sparkle appcast `<description>` and the GitHub Release body, so writing the marker before packaging
  keeps them in agreement — `check-artifact-conformance.sh`'s `notes` check (see Release notes, "Three
  enforcement layers", above) now asserts that equality at package time. The reason stands regardless: a
  10.9 user's Sparkle update dialog should show the same notes the Release page shows, and a marker
  added later would leave it one line short of that. **The marker is appended as its OWN paragraph —
  the blank line above it is load-bearing, not cosmetic.** Markdown joins consecutive lines, so a
  marker welded to the footer's last line renders in that same dialog as one run-on sentence ending in
  a raw 64-character hash: `Requires Mac OS X 10.9.5 or later. All changes since 9.9p2-mavericks.5
  Mavergreen-State: v1:sha256:3f78…`. And the marker's *shape* is read by one family rule
  (`lib.sh`'s `state_marker`), never re-implemented per caller: while the reader and the writer
  disagreed, an older-format marker was "nothing recorded" to `release-needed.sh` and "a CONFLICTING
  record" to `release-state-record.sh`, which exits 3 — every migrated repo red, nightly, with no
  self-healing path. `release-needed.sh --digest D --version V [--repo R]`
  answers whether that state is already out — `PUBLISH`, `SKIP=already-released/<tag>`, or
  `SKIP=unreadable-marker/<tag>` when some release records a marker in a format this shipyard cannot
  read (see the wire-format rule below). Drafts are excluded; a `gh` failure is a failure, never a
  decision. `reconcile.yml` is the nightly backstop that calls both and dispatches the real release
  workflow when nothing realises the declared state — it reads and dispatches only
  (`contents: read`, `actions: write`) and never writes a release body. **Deliberately cheap**: a
  quiet night costs one API call per repo, not a build — a scheduled job that built each product to
  check it would be fourteen macOS builds a night. **Idempotent only if the caller's `release.yml`
  makes it so**: `reconcile.yml` dispatches unconditionally once `release-needed.sh` says `PUBLISH`;
  nothing stops a second dispatch, or a reconcile run racing a push-triggered release, from also
  answering `PUBLISH` before the first run's release lands. The dispatched run is safe from
  double-publishing only when its own `release.yml` re-checks before it cuts a tag — gates its
  publish decision on `release-needed.sh` (or an equivalent digest check) rather than on version.sh
  alone. A `workflow_dispatch` mode that always cuts `N+1` (a `local_release=true` path whose
  version.sh runs in `local` mode unconditionally, the way ed25519's does today) has no such gate:
  it gets a new release on every dispatch, race or not, and "recomputes the same digest and stops"
  does not hold for it. ca-certs shows the gated shape. Its `reconcile.yml` caller dispatches with
  `dispatch-field: reconcile=true`, and `release.yml`'s `reconcile` input selects `local` mode and
  then publishes only if `release-needed.sh` still says `PUBLISH`. A human's `local_release=true`
  stays ungated, because choosing it by hand is the decision to publish.
- **One decision: `release-decision.sh` (QUEUE 230).** A migrated `release.yml` asks it on every push
  and dispatch, and nothing else publishes (no repackage caller). On main it publishes when the
  declared state has no release, or when own code (`own-code-pathspecs.sh`) changed since the release
  carrying that state, under EVERY scheme: that is QUEUE 232's ruling, so a first-party product's
  own-code merge releases itself rather than waiting for a hand-bumped `UPSTREAM_VERSION`. Only under
  `port` does "the auto version is not a tag yet" mean anything (a new upstream, N=1); every other
  scheme's auto version is always the next one, so it publishes at that version, while port publishes
  `N+1` in `local` mode. A person's `local_release` dispatch publishes ungated; the same dispatch from
  a `*[bot]` actor (reconcile, a retry) is gated like a push, so a reconcile racing the push that
  already published cuts nothing. A product that deliberately batches own-code changes declares a
  hold (`- hold: <reason; until …>`) instead of relying on a manual bump.
- **A version match is NEVER a state match, and `release-needed.sh` does not look at the version.**
  `version.sh auto` returns the *existing* tag's `N` whenever the upstream already has one, so it maps
  every declared state of a given upstream to **one** version. An earlier cut inferred
  "already released" from a version match and then backfilled the digest onto the release it had
  guessed — cementing an unreleased ingredient bump as released, with no later reconcile ever looking
  again. **To mark a release that predates this design**, compute its digest from the tree it
  published and record it once, by hand or in a migration workflow:
  `release-state-record.sh --tag T --digest "$(release-state.sh --ref T)" [--repo R]`. `--ref` renders
  the *current* declaration using *that revision's* values, which is exactly the question worth
  asking — a pre-migration tag has no `## Declared state` section of its own.
- **Two rules an implementer otherwise gets wrong.** Every publish requires `refs/heads/main`,
  a dispatch included — the digest says whether a state *should* be released, not whether it is
  *declared*. A dispatch on another branch builds and tests but never publishes:
  `release-needed.sh` answers `SKIP=not-main`, `check-release-version.sh --publishing yes` refuses,
  and `publish-release.yml` refuses as the backstop. And the rendering is a **wire format**: changing it invalidates every recorded digest,
  so a format bump means recompute, never republish — recompute each affected release's digest with
  `--ref <tag>` and re-record it. Until then `release-needed.sh` refuses to publish rather than read
  an unreadable marker as an absent one.
- **shipyard itself does not adopt this.** Its version is `v<line>.N` (scheme `counter`), so its
  own state changes on every push, and every push already publishes by design (see "Release
  workflow" above and shipyard's own `INGREDIENTS.md`). That is shipyard's declared exception, not a
  pattern to copy — shipyard has no `## Declared state` section of its own.

## Version scaffolding (shared, wrapped)

- **`version.sh`, `lib.sh`, and `release-notes-file.sh` live in shipyard.** A repo carries only
  thin wrappers: `build/msc.sh` locates the installed scripts (`$SHIPYARD_SCRIPTS`, else where
  `shipyard-cmake`'s `find_package(MavericksShipyard)` lands), and `build/version.sh` / `build/release-notes-file.sh` exec the shared
  implementation. Only the product name passed to the notes builder is genuinely per-repo.
- **`resolve-version.sh` stays the build-time reader of `VERSION`**, and `release.yml` writes `VERSION`
  from the tag `release-version.sh` derived, so every build job agrees with the gates.
- Wrapping rather than deleting keeps every call site working: `sh build/version.sh auto` on a dev
  box, the repo's own tests, `versions.sh`, and the release workflow.
- **`$MAVERICKS_ROOT` is the family-wide root variable** the shared logic reads. The wrapper sets it
  from its own location (a wrapper knows its repo definitively); `lib.sh` only defaults it, since it
  may be sourced where the root is already established. Repo-specific helpers go in the repo's
  `lib.sh` *after* sourcing the shared one — never as a copy of a shared function.
- **Install shipyard before computing the version** in CI: the wrapper needs `$SHIPYARD_SCRIPTS`.
- If a repo's test copies `build/` into a temp dir, copy **all** of `build/*.sh`. Cherry-picking a
  named subset silently breaks a wrapper that sources `msc.sh` — it caught two repos.

## Publishing a release

- **Publish with the shared workflow, never by hand.** A publish job is:
  ```yaml
  publish:
    needs: [version-check, build]
    if: needs.build.outputs.publish == 'true'
    permissions: { contents: write }
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
    with:
      version: "${{ needs.build.outputs.version }}"
      product: <short>
      release-mode: "${{ needs.build.outputs.release-mode }}"
      artifact: <artifact name>
  ```
  `publish-release.yml` re-derives the version at the commit it publishes and refuses a mismatch, or a
  version with no committed notes, before any upload.
- **A repo's FIRST EVER release needs a README a human has read.** `publish-release.yml` refuses it
  while the README still carries the generated marker line — plain visible prose under the heading,
  not an HTML comment, so it renders on the repo's front page:
  ```markdown
  # <project>

  **This README has not been read or edited by a human yet.** Until it has, this project cannot cut
  its first release.
  ```
  A new repo ships that line; a human reads the README, makes it say what the project is, and
  deletes it. The gate keys on the substring `not been read or edited by a human`, so the wording
  around it is yours. Only the first release is gated — "has released before" is read as "has any
  release" (the Releases API, `gh api repos/<repo>/releases?per_page=1`), because a repo that has
  published has a README somebody shipped. **Not "has any tag"**: an earlier version of the check
  tested that, and it fails open — a repo carrying an unrelated tag (a `backup/*` from a rebase, an
  old annotation, anything a human pushed once) looks like it has already published and the gate
  silently switches itself off, the worst behaviour available to a guard. Three such tags were found
  sitting in one family checkout. This job checks out shipyard, never the calling repo, so there is
  no working tree to read locally; `GH_TOKEN` is the job's own token, because the unauthenticated
  API limit (60/hour) is shared across every runner's outbound IP and an authenticated read is the
  difference between a guard and a coin flip. The README itself is fetched at the commit being
  released (`target-commitish`, defaulting to `github.sha`), not the default branch's head — the
  release is cut from that commit, and that is the README the release will be read beside; a missing
  README is the underlying script's to refuse, so an empty fetch still runs it. Nothing inspects git
  authorship: it cannot tell a human's edit from an assistant committing a human's words, and the
  publish job has no checkout of your repo to inspect anyway. The point is narrow and worth it — the
  README is the page every visitor lands on, and nobody reads their own front door until something
  makes them.

- Put the assets **and** `RELEASE_NOTES.md` in that artifact. The workflow regenerates `SHA256SUMS`
  (so drop any local `shasum` step), uses the notes as the Release body, and **fails if the notes are
  missing or empty**. An empty body is not a degraded release, it is the defect this removes: tailscale
  shipped one on every release — including hand-tagged ones that had a committed notes file — and
  swift-runtime set no body at all, because that wiring was per-repo.
- **A product with nothing to attach publishes its notes alone: `assets: none`.** A GitHub Action
  (mavericks-vm) is consumed by its tag, so a tarball of its tree only duplicates GitHub's own source
  downloads. `with: { ..., assets: none }` keeps every notes check, makes no `SHA256SUMS`, and refuses
  an artifact that holds anything besides the notes. The default, `required`, is unchanged: an
  artifact with no assets still fails, because for every other product that is a broken build. Say
  so as a deviation in INGREDIENTS.md (`release-assets: none`, with its reason).
- It publishes with `action-gh-release` (`tag_name` + `target_commitish`), which mints the tag inline.
  The dispatch-cut repos need that: a `GITHUB_TOKEN`-pushed tag triggers nothing.
- **A failed upload must not strand a draft.** `action-gh-release` creates the release as a *draft*,
  uploads, and publishes (minting the tag) only once every upload succeeds — and it does not retry a
  failed upload. golang's `1.26.8-mavericks.3` lost one `.pkg` to `other side closed` and sat as a
  tagless draft: invisible to Renovate, the appcast and every sibling, its ingredient bump unshipped,
  with only a red run to show for it. So `publish-release.yml` makes three attempts, deleting this
  tag's draft before each retry (`delete-draft-release.sh`: drafts of exactly this tag, never a
  published release), and deletes it after the last failure too. **Recovery is "Re-run failed jobs"**
  — the build artifacts are kept and the tag is still free — unless the caller's `main` gained a
  workflow change since the run started (the tag then 403s; re-dispatch).
  **The final cleanup step must key on the FIRST attempt's outcome, not the last.** If it checked
  `steps.publish3.outcome == 'failure'` instead, a failure in an *intermediate* step (the
  draft-delete-and-sleep between attempts, not the publish attempt itself) leaves `publish3` at
  `skipped`, never `failure` — so that condition is silently false, cleanup never runs, and a draft
  from the first attempt is left stranded with nothing to show for it. Keying on `publish1.outcome`
  together with `failure()` catches every path that could have created a draft, not just the one
  where the last attempt is the one that failed.
- **A repo that ships the tooling publishes itself with the commit under test, not with `@v1`.**
  shipyard's own `release.yml` reaches `publish-release.yml` and `scan-for-key.yml` by a local `uses:`
  path, and pins their inner checkout to the same commit (`shipyard-ref`). Publishing through `@v1`
  would ship a version using the *previous* version's tooling, which by construction cannot catch a
  defect in the tooling being shipped. The same reasoning applies to any repo whose release artifacts
  are what the release process runs on.

### An existing tag refuses the publish

Any existing tag refuses the publish, with no exception for the run's own tag. Two runs can derive the
same version and both build it; the loser publishes nothing and re-dispatches, since the version is
already baked into its pkg and appcast. A pushed tag is a hand-chosen version, so no workflow triggers
on one (fleet's `no-tag-trigger`). Revisit if a release path that needs a tag-triggered run returns.

## Release notes

- **One generator, called directly: `$SHIPYARD_SCRIPTS/release-notes.sh`.** This is now the family
  shape, not one option among several — every product repo and shipyard itself call it
  straight from `release.yml`. It writes the ONE file that becomes both the Sparkle appcast
  `<description>` and the GitHub Release body, so the two cannot disagree:
  ```sh
  sh "$SHIPYARD_SCRIPTS/release-notes.sh" --tag "$TAG" --version "$FULL" \
     --product OpenSSH --min-os 10.9.5 --out dist/RELEASE_NOTES.md
  ```
  `--product` is the BARE product noun; the script composes the family's prose register
  (`## OpenSSH 9.9p2 for Mavericks (9.9p2-mavericks.6)`, and `## Porthole 20260802.6` for a
  self-upstream product that is its own upstream). `--min-os` emits the install-floor line — omit it
  for a product that is not a 10.9 `.pkg`. `--line` scopes the baseline for a repo shipping parallel
  lines (golang's `1.26`); it is normalized internally, so both `1.26` and `1.26.*` work.
  The generator `cd`s to the repo root before it runs, so **`--out` resolves against the repo root**,
  not the caller's cwd — a relative path from a subdirectory (a `build/` step, say) will not land where
  you typed it; pass an absolute path or one rooted at `$MAVERICKS_ROOT` from anywhere but the root.
- **`release-notes-file.sh` is now legacy — no product repo calls it.** It was kept as a thin
  back-compat wrapper (positional `<TAG> <FULL_VERSION> [PRODUCT_NAME]`, `MAVERICKS_NOTES_LINE`
  forwarded to `--line`) specifically so the repos still on the old signature would get the standard
  body before each migrated. The per-repo migration (2026-09-12) converted every remaining caller to
  the direct form above; a repo-wide grep across all 13 product repos finds zero callers of
  `release-notes-file.sh` left (shipyard itself still references it — in the wrapper, its test, a historical comment in `check-shell-portability.sh`, and this doc — since it is not deleted; that is a separate decision). But a new or copied workflow that
  calls it is drift, not precedent: write the direct call instead.
- **macho-tools is deliberately out of scope for this migration.** It has no release infrastructure at
  all (no `release.yml`, no `.pkg`, no updater) to point at the generator; its own plan needs
  correcting before any release-notes work applies to it.
- **The per-repo `--product` noun is a DECISION, not a derivation.** The generator can't infer
  register or brand from a bare upstream name, so each repo's choice is recorded here — read it before
  re-litigating "Linux 1Password" or "Container Tools":

  | Repo | `--product` | Why, where not obvious |
  |---|---|---|
  | openssh | `OpenSSH` | |
  | 1password | `Linux 1Password` | Porthole preset — the Linux-ness IS the product |
  | signal-desktop | `Linux Signal Desktop` | same shape as 1password |
  | porthole | `Porthole` | self-upstream |
  | container-tools | `Container Tools` (bare — no "for Mavericks") | its version is `<date>-mavericks.N`, which the generator's title logic reads as the PORT shape (it has a `-mavericks.` axis), and that template already appends " for Mavericks" itself — passing the longer descriptor would double it |
  | clang | `Clang` | |
  | golang | `Go` | |
  | recaulk | `Recaulk` | self-upstream |
  | ed25519 | `ed25519` (lowercase) | upstream's own spelling |
  | tailscale | `Tailscale` | |
  | swift | `Swift` | |
  | magic-trackpad2 | `Mavericks Trackpad 2` | genuinely self-upstream (`vX.Y.Z`, no `-mavericks.N`) |
  | ca-certs | `CA Certificates` | the version is NSS's (`3.130.0`); the roots are Mozilla's data, not a product of ours |

  (shipyard itself, a caller but not a "product", passes `Shipyard`.)
- **`--line` takes the prefix the TAGS carry, not the repo's own product id or any other per-repo
  identifier.** golang's product id is `126` (tree `/usr/local/mavergreen/go126`), but its release
  tags are `1.26.7-mavericks.N`, so `--line` must be `1.26` (derived in `release.yml` as
  `printf '%s' "$VER" | cut -d. -f1,2`) — the identifier used elsewhere (`126`) matches nothing against
  `previous-release-tag.sh`'s glob (it compares to real tags like `1.26.*-mavericks.*`). **An unmatched
  glob is now fatal for a repackage**, not a silent drop: `release-notes.sh` refuses to ship a
  repackage with no compare link and no ingredient section, naming the fix in the failure ("pass the
  prefix the tags actually carry (1.26, not 126)") rather than publishing a body that only looks
  complete because the title and `### What changed` are still there. (A brand-new upstream,
  `-mavericks.1`, has no baseline to be missing and is unaffected.) clang's `--line 22`
  (`${CLANG_LINE:-22}`) is correct only because its own tags happen to start `22.1.1-…` — the directory
  name and the version prefix coincide there by chance, not by rule. This bit the migration plan itself
  before it was corrected against the real tags; verify a line's actual tag shape, never assume it
  matches its directory name.
- **`--min-os` must describe what the shipped `.pkg` actually declares, verified against the artifact
  — not assumed from a survey.** A survey got this wrong twice before each repo's real build was
  checked. As migrated:

  | `--min-os` passed | Repos |
  |---|---|
    | `10.9.5` | 1password, signal-desktop, porthole (bare `10.9` until the 2026-09-22 flag day, which found it was drift), openssh, container-tools, clang, golang, macports-legacy-support, ed25519, tailscale, swift, magic-trackpad2, ca-certs, shipyard |

  **Dual-product repos (clang-22, golang), until each family merges: the notes' floor line describes
  the plain product's `.pkg` (`clang22`, `go126`), while each appcast enforces its own artifact's real
  minimum — this split is deliberate, do not "fix" it.** Both repos pass `--min-os 10.9.5` to
  `release-notes.sh` because that describes the flagship most users install; the second product's own
  (`clang22-cross`, `go126-cross`) `sign_and_appcast.sh` call separately passes `--min-os 11.0` for
  its own appcast feed, independent of what the notes say. That product TARGETS 10.9 but RUNS on
  11.0+ (see Artifact conformance, "structure matters more than it looks") — the notes describe one
  product, the appcast enforces each product's own truth, and they
  are allowed to disagree on purpose.
- **Every footer line gets a blank line BEFORE it, never after the line it follows.** `gen_appcast.sh`'s
  `md_to_html` joins consecutive non-blank lines into one `<p>` — correct Markdown — so a compare link
  written directly under the floor line renders in the Sparkle dialog as one run-on sentence whose
  second half is a link (`Requires Mac OS X 10.9.5 or later. All changes since 9.9p2-mavericks.5`).
  That shipped in every release from the generator's landing until it was fixed. The rule binds
  anything appended **after** the generator hands the file off, in another repo's script — the
  `Mavergreen-State:` marker above is the live case — and the separator is emitted only when
  something already precedes it, since a footer that opens with a blank line renders an empty leading
  `<p>`.
- **Release notes are files, not prose.** What a release says beyond the generated sections is a few
  small files, each one checkable fact or one checkable sentence; an agent may write them, a check that
  passes is the approval, and nothing in a release waits on a human. Today's layout:

  ```
  release-notes/next/
    changes/<slug>      one per user-visible change; <slug> is [a-z0-9-]+ and orders them by ls
                        line 1: one sentence; no other lines
    rebuild             OPTIONAL: present means users must rebuild something; line 1 says what
    requires/<short>    OPTIONAL: a dependency newly required or raised; <short> is a registered
                        product short name; line 1 is its minimum version
    kind                semver only: major, minor or patch
  release-notes/notice  OPTIONAL, standing: line 1 opens every release's footer
  ```

  **A release's notes are the entries under `next/` added since the previous release tag**, read from
  git history by `release-notes-entries.sh` (`kind`, `rebuild` and `requires/<short>` also count when
  changed). No branch names the version it will ship as, so branches in flight never collide and a
  release that lands first never strands another's notes. Entries stay in `next/` after they ship; a
  shipped `changes/<slug>` is never edited (a new sentence is a new slug), and deleting one ships
  nothing. A directory named for a released tag is history and stays; one named for any version not yet
  tagged is refused by `check-release-version.sh` and `release-notes.sh`, saying to `git mv` its entries
  into `next/`. A repo still holding such a directory moves it on its next touch. Revisit if
  `next/` growing makes the tree hard to read: prune shipped entries then, as `fleet check` warns.

  **Every published version adds a `release-notes/next/changes/<slug>`**, at least one, checked by
  `check-release-version.sh` in `version-check` and again in `publish-release.yml`. Only a run that
  publishes needs them; a feedback push does not. The one exception is a **pins-only release**: since
  the last release tag no own code changed (`own-code-pathspecs.sh`'s list, with the declared upstream
  file excluded), at least one pin did (for `port`, `UPSTREAM_VERSION` and the declared upstream file;
  `components/*/version`, `ingredients/**`, a declared-state file, an ingredient pin, a
  `- pin:<glob>: <reason>` file, an action's ref), and the generated notes say what moved
  (`### Build ingredients`, `### Pinned actions` or `- New upstream: `). `release-notes.sh` writes
  `### Build ingredients` for every such pin but an upstream, with or without a repackage caller, so
  `version-check` and the publish gate agree. A repo declares pins outside that list under
  `## Conformance deviations` as `- pin:<glob>: <reason>` (shipyard: `scripts/*.pin`). Outside `port`,
  `UPSTREAM_VERSION` is no pin: a `counter`'s line moves by a committed edit with notes. An action's
  ref is a step's or job's `uses: OWNER/REPO[/PATH]@REF` line under `.github/` whose `@REF` changed,
  with at most its trailing `# VERSION` comment beside it; any other change under `.github/` needs
  committed notes. A Renovate upstream bump, an ingredient's `.N+1` and an action's ref bump are this
  case, covered by the generated notes. Committed notes are required whenever own code or packaging
  changed. Revisit if generated notes mislead about what changed, or a ref bump that changes behaviour
  users notice ships with no committed note.

  **semver writes `release-notes/next/kind`**: one word, `major`, `minor` or `patch`, and the version is
  exactly that step from the newest semver tag. A `kind` unchanged since that tag is the last release's,
  so it is the patch step and a publishing run refuses it. The agent writing the notes classifies from the diff
  since that tag: removed or changed public behaviour is `major`; new behaviour is `minor`; fixes only is
  `patch`. It may be wrong; it may not skip. A semver release with no `kind` is refused.

  A repo that tags products separately (swift) nests the same under `release-notes/<short>/`, `notice`
  included, and passes `--short <short>` to `release-notes.sh`; given it, and when that directory
  exists, only the nested tree is read. An unknown entry in `next/` fails the release, naming it;
  nothing else from the directory reaches the body. Beside `next/` only an existing tag's directory or
  a registered product's nest may sit. A minted tag regenerates from its own commit's entries. At the flag day the tree moves under
  `.mavergreen/`: `changes/` and `rebuild` to `.mavergreen/release-notes/next/`, `requires/` is derived
  from `products/<short>/requires/<dep>/min` changing since the previous tag, and `notice` becomes
  `products/<short>/notice`.

  **Every sentence is checked by `check-release-sentence.sh`** (`changes/*`, `rebuild`, `notice`; its
  header lists every rule, one per line, and its test holds the cases, so they are not restated here),
  and `requires/<short>` is checked as a registered short name plus a version. A file that fails is
  refused, never trimmed. A publishing run's `check-release-version.sh` refuses the same sentences, so
  `version-check` fails before any macOS job starts. Check each file before committing it:

  ```sh
  sh "$SHIPYARD_SCRIPTS/check-release-sentence.sh" release-notes/next/changes/<slug>
  ```

  (shipyard's own notes add `--allow shipyard`). To see the whole body, render it from the repo root
  with tags fetched, as the release would: `sh "$SHIPYARD_SCRIPTS/release-notes.sh" --tag <TAG>
  --version <VERSION> --product <noun> --out "$TMPDIR/notes.md"` (plus the `--line`, `--min-os` and
  `--short` the repo's `release.yml` passes).

  `release-notes/` is not own code, so committing the notes does not move a date version.

  **Legacy `.md` prose.** A tag is *minted* when it exists locally on a commit other than `HEAD`
  (checkouts are fetch-depth 0; publish-release.yml mints the tag after the notes are built). A
  `release-notes/<TAG>.md` for a tag not minted is refused, with a message naming the directory form.
  For a minted tag it is published verbatim with no mark required, right after the title and before
  `### Before you update`, with any `<!-- edited by a human -->` line stripped; a minted tag's
  entries (or its historical `release-notes/<TAG>/`) render without the sentence check, so tightening the check never reddens the
  regeneration of a published release. Old tags' `.md` files stay as they are.

  **Writing rules** for the sentences, which the check cannot test (from the `i-have-adhd` skill, MIT;
  its file disables model invocation, so agents cannot load it):
  - Lead with the effect on the user, or the action they take: "Stop now stays stopped until you start
    Docker again." not "Fixed an issue where...".
  - One bounded thing per sentence; a second change is a second file.
  - Concrete: name the menu item, command or program; no "various", "some", "improvements".
  - No tangents, no reasons, no history; before → now when the old behaviour was visible.

  Known limits, install steps and usage belong in the repo's README, not in a release. The human-edit
  mark `<!-- edited by a human -->` is retired: `release-notes.sh` neither requires nor writes it, and
  `check-release-notes.sh` still refuses a body that carries it.
- **The shape, in order:** title; a minted tag's legacy `.md` prose; `### Before you update` when `requires/` or `rebuild` exists (one
  `- Install <short> <min> or later first.` bullet per requirement, then the `rebuild` line); `### What
  changed` (the `changes/` bullets first, then the generated upstream line, which with `changes/`
  present never says "packaging changes only": a port's repackage that moved no pin and no patch
  says `- Built on upstream <P> <UP> (no upstream change).`); `### Our patches` when one of our modifications
  changed; `### Build ingredients` when a pin moved; then a footer (`notice` first, then the floor
  line and a compare link). A release with no `next/` entries still says what changed.
  `patch-notes.sh` finds "our patches" as any `*.patch`/`*.diff`, or anything under a `patches/` or
  `overlays/` directory, at any depth (never `release-notes/`, and never a pin `ingredient-notes.sh`
  already reports), changed since the previous tag — so a repackage that adds one (tailscale's
  `darwin-exit-nodes.patch`) no longer claims "packaging changes only". **A minted legacy `.md` must
  NOT carry its own title**: the generator emits the title itself and slots the prose verbatim after
  it, so a note beginning with a heading produces two. **Two files still do** (historical, so a
  regeneration of one of these exact tags would be a surprise without this list):
  - clang: `22.1.1-mavericks.1.md` (own `## ` title)
  - swift-toolchain: `6.3.3-mavericks.1.md` (own `# ` title — one level off, same defect)

  The family's per-repo `release-notes/README.md` files still describe the old convention; each is
  replaced by one generated line pointing here in the migration of that repo's next release, not by a
  sweep.
- **Three generator defects surfaced by this migration's family sweep, fixed before any product push**
  (`f54a0cd`, `a566a06`, `26d6139`): `ingredient-notes.sh` dispatched per-key vs. opaque-blob rendering
  by filename extension (`*.sh`), so a `KEY=VALUE` pin file under any other name (swift-toolchain's
  `pins.env`) fell into the byte-delta fallback and reported a rewritten DERIVED expression as an
  ingredient move that never happened; `ingredient-pins.sh` understood only a whole-path
  `own-upstream-paths` entry, so `repackage-decision.sh`'s `path:KEY` form (`pins.env:SWIFT_VERSION`)
  was silently ignored there, leaving the repackage trigger and the release notes free to disagree on
  the swift repos' own-upstream bump; and the footer's `---` rule printed even with nothing after it.
  Switching the first defect's dispatch from extension to content (does this file contain a
  `KEY=VALUE` line?) then needed two more review rounds to hold: an uppercase-only key class still
  matched a base64 CA-bundle padding line (`MK9=`) as a one-line "assignment", which would have
  published base64 fragments as a build ingredient on golang's next CA-bundle refresh had the first
  round shipped alone — caught before it ever reached a real release. **The shape worth remembering:
  two scripts were answering the same question differently** — `repackage-decision.sh` decides
  whether a pin is the repo's own upstream, and `ingredient-pins.sh` had to re-derive that same answer
  from the same YAML and, until this fix, got it wrong. A future split of "decide X" from "act on X
  already decided" needs one shared decision, never two independent parses of the same input.
- **REQUIRED: every moved ingredient links to where its change is described.** `ingredient-notes.sh`
  ends each `### Build ingredients` bullet with a link, resolved per pin (the file plus its KEY), the
  first source that answers winning:
  1. a `REF`, `TAG` or `VERSION` key in a `KEY=VALUE` pin that also carries
     `REPO=https://github.com/<owner>/<repo>[.git]` links `<repo>/compare/<old>...<new>`. Only that key:
     `BASE=` beside it in container-tools' `components/boot2docker/version` is a Debian image, and a
     boot2docker compare would be a confidently wrong link for it;
  2. the Renovate `customManager` that owns the pin — the repo's `.github/renovate.json` first, then
     the shipyard preset it extends — where "owns" means its `managerFilePatterns` match the path and
     its `matchStrings` put `currentValue` (or, with none, `currentDigest`) on that KEY's own line
     (any line, for a whole-file pin). `github-releases` and `github-release-attachments` link
     `https://github.com/<owner>/<repo>/releases/tag/<tag>`, `github-tags` links
     `compare/<old tag>...<new tag>`; the tag is the version with `extractVersionTemplate`'s literal
     text around `(?<version>…)` put back (`^v(?<version>.+)$` → `v<version>`,
     `^swift-(?<version>.+)-RELEASE$` → `swift-<version>-RELEASE`), and `<owner>/<repo>` is
     `packageNameTemplate`, else `depNameTemplate` when it has that shape. A template that is anything
     but literal text around that one group — an optional `^v?`, alternation, a class — cannot say
     which tag exists, so the manager owns the pin with no link rather than guess; so does a manager on
     any other datasource (docker, git-refs). A manager whose upstream always tags with a `v` says
     `^v`, not `^v?`;
  3. this repo's own compare view, `https://github.com/<owner>/<repo>/compare/<prev tag>...<tag>`,
     for a pin that is a whole file of this repo (our patch, script or template, a vendored blob like
     `vendor/cacert.pem`, a TSV, a one-line version file no manager links), and for a KEY of a
     `KEY=VALUE` pin that no manager owns (golang's `CA_SHA256` moving with `cacert.pem`, a config
     literal like `MACOS_MIN`): the diff between the two releases is where its change is described.
     A KEY a manager owns but cannot link (boot2docker's `BASE`, a `^v?` template) is not ours to
     describe and goes on to 4. `<owner>/<repo>` is `GITHUB_REPOSITORY`, else the registry entry for
     the lowercased product noun; with neither, this source does not apply;
  4. otherwise a declared reason under `INGREDIENTS.md`'s `## Conformance deviations`:
     `- unlinked:<pin path>[:KEY]: <reason>`, and the bullet ends `(no change notes: <reason>)`. The
     scope is a shell glob matched against `<path>` or `<path>:<KEY>`, and `*` spans the colon: an
     exact path does not cover a KEY in it, but a file glob does (`- unlinked:components/*: …` covers
     every KEY of every file under `components/`). An unscoped `- unlinked: …` or `- unlinked:*: …`
     would switch the rule off for the whole repo, so `deviations.sh` refuses it.

  **One bump, one bullet:** in one pin file, when a key with a link moved or was added, every other
  key of that file that moved or was added and has no owning manager of its own is part of that bump
  — a `DIGEST` with its `REF`, python-315 sqlite's `SHA256` and `YEAR` with its `VERSION`, swift's
  `*_SHA` and `*_TARBALL_SHA256` with their release keys, a new component file's `REPO` and `DIGEST`
  with its `REF`, a `TARBALL_SHA256` added beside a moved `REF` — and gets no bullet. A key with its
  own manager keeps its own bullet and link rule (boot2docker's `BASE`, which the docker manager owns,
  still needs `unlinked:`). When no key in the file is linked, nothing folds: a `DIGEST` moving alone
  is upstream re-tagging the same ref, and it links this repo's compare view like any unowned KEY.

  A bullet with none of these is bare, and **`check-release-notes.sh` refuses it**, naming the pin
  and the fixes — so the generator's self-check stops the release (saying the fix is in the repo,
  not the generator), and `publish-release.yml` stops a hand-rolled body. A `removed` or `still used, now computed` bullet moved nothing upstream
  and needs no link. Reading Renovate's JSON takes python3 (`renovate-link.py`); release notes are
  generated in CI only, and the shipyard pkg installs `default.json` beside its `scripts/` for it.
  container-tools 20260727-mavericks.37's whole ingredient section was
  `- **docker-cli / REF**: v29.9.0 -> v29.9.1`, with docker/cli's notes left for the reader to find.
- **REQUIRED: a self-upstream release says why it was cut**, mirroring a port's repackage wording:
  `- First release of <product> <version>.` with no earlier release; for a `YYYYMMDD.N` version on
  the same date as the previous one, `- Rebuilt because build ingredients moved (below); no change to
  <product> itself.` when a pin moved, else `- Repackage of <product> <date>; packaging changes only.`;
  with `changes/` present, a pin that moved gives `- Rebuilt because build ingredients moved (below).`
  (the changes say what changed in the product), and none gives the `New release` line below;
  otherwise `- New release of <product> <version> (was <prev>).` and a
  `[Changes since <prev>](https://github.com/<owner>/<repo>/compare/<prev tag>...<tag>)` line, the
  repo from `GITHUB_REPOSITORY`, else the registry entry for the lowercased product noun; with
  neither, the link line is left out rather than guessed. It used to say "Release of <product>
  <version>." for every one, so an ingredient-only repackage read like new code. "First release" is
  a claim, so a checkout with no tags at all stops instead of making it when the repo evidently has
  earlier releases: a `YYYYMMDD.N` with N > 1, or, in CI, any release `gh release list` finds.
  A port with `changes/` and no moved pin or patch says
  `- Built on upstream <product> <upstream> (no upstream change).` instead.
- **A self-upstream repo gets a real baseline too, via `--tag-glob`.**
  `previous-release-tag.sh`'s default glob is `*-mavericks.*`, which never matches a self-upstream
  repo's own tags — shipyard (`vX.Y.Z`), porthole (`YYYYMMDD.N`), magic-trackpad2 (`vX.Y.Z`) — so those
  three used to get neither a compare link nor a `### Build ingredients` section, even where a real one
  existed: porthole has four Renovate-tracked ingredient pins (skalibs, s6, the Debian base image,
  xpra — see its `INGREDIENTS.md`) its own generated notes could never have named. `--tag-glob PATTERN`
  takes a tag shape verbatim instead of the `<upstream>-mavericks.*` shape every ported repo carries.
  **No repo passes it for notes**: `release-notes.sh` derives the glob from the tag being published
  (`v*.*.*` for `vX.Y.Z`, `[0-9]*` for porthole's `YYYYMMDD.N`) and calls `previous-release-tag.sh`
  itself, so all three got a baseline with no per-repo change. The `--tag-glob 'v*.*.*'` you will find
  in shipyard's own `release.yml` is a different caller — `assert_appcast_upgradeable.sh`. A leading `v` is
  stripped ONLY under `--tag-glob`, never unconditionally — legacysupport carries a stray
  `v1.5.2-mavericks.1` tag beside the real `1.5.2-mavericks.1`, and stripping `v` on the default path
  would let the two collide.
- **A pin that stops being a literal is still a real ingredient — just no longer a movable one.**
  swift-runtime's `build.sh` pin `SWIFT_TAG` used to be a literal `KEY=VALUE` line and is now a DERIVED
  expression (`SWIFT_TAG="swift-${SWIFT_VERSION}-RELEASE"`), exactly what "derive, never repeat" (above)
  asks for. That used to read in the notes as `removed` — the same false statement in the other
  direction from the `pins.env` false-positive above. It now reads
  `still used, now computed rather than pinned (was <old value>)`, and never opens a
  `### Build ingredients` section by itself: a pure derive-refactor with no literal pin actually
  moving must still produce no section and no "rebuilt because build ingredients moved" claim — only
  a real move earns the section, and the derived-pin bullet rides along with it when one does.
- **Every gap is FATAL, and names its cause.** Notes used to be prose that must never fail a release,
  so every generated fragment was appended with `|| true` and `2>/dev/null` — which meant a broken
  hook, an unreadable pin, or a shallow checkout produced a *shorter* body and a green run. openssh
  never listed a moved ingredient in any release (its comparison key skipped every `9.9p2` tag —
  see `comparison_key()` below), and signal-desktop shipped a new upstream with no link. Fatal now: no
  visible tags when the version implies an earlier release exists (a shallow or tagless checkout
  cannot decide new-upstream vs. repackage), a new upstream whose hook is missing (unless
  `INGREDIENTS.md` declares `No upstream release notes: <reason>`) or broken, a repackage caller whose
  ingredient pins cannot be read, an ambiguous caller (the conventional-path workflow isn't the one
  calling `repackage-on-ingredient-bump.yml`, and more than one other workflow does), an empty result.
- **Three enforcement layers, because each catches what the others structurally cannot.** The **gate**
  (`check-family-conventions.sh` check 14, on every PR) asks whether a repo's `release.yml` actually
  calls `release-notes.sh` — wiring, checked before anything ships, where a human can still fix it
  cheaply. The **publisher** (`check-release-notes.sh`, run from `publish-release.yml` at release time)
  asks whether the body about to be published has the family shape, which the gate cannot see: a
  workflow can be correctly wired and still hand the generator arguments that yield a malformed body.
  The **conformance** check (`check-artifact-conformance.sh`'s `notes` check, at package time, see
  "Artifact conformance" below) asks whether the Sparkle appcast's `<description>` and the GitHub
  Release body actually agree, which neither the gate nor the publisher can see, since both run before
  the appcast exists. Passing any two of these leaves a real gap: it is exactly how six products used
  to publish "Automated release for Mac OS X 10.9 (Mavericks)." as their entire notes, tailscale shipped
  an empty body, and a 10.9 user's update dialog could quietly show different words than the Release
  page. Each layer sits at the one point in the pipeline where its failure is visible.
- **`check-release-notes.sh <file> <version>`** is the publisher's shape check: a title naming this
  exact version, a `### What changed`, no empty section, a non-empty body. **A leading `v` is not part
  of the version** — shipyard tags `v1.0.209` but its generated title reads `## Shipyard 1.0.209` — so
  the check strips a leading `v` before comparing (guarded against the degenerate case where the
  version literally IS `v`, where stripping would leave an empty string that glob-matches anything).
  The generator self-checks what it just wrote with it, and `publish-release.yml` calls it again at
  release time — checked structurally (the call carries no `||`/`&&`/`;`/pipe fallback and no `set +e`
  precedes it), not by grepping for a token list, so `|| true`, `|| exit 0`, or wrapping the call in
  `set +e` are all caught the same as an outright missing call.
- **`comparison_key()` in `lib/vercmp.sh` (sourced by `lib.sh`) is the one Sparkle-comparable-version derivation**
  (`-mavericks.N` and `-mavergreen.N` → `.N`, and OpenSSH-portable's `9.9p2` → `9.9.2`), now shared by `gen_appcast.sh` and
  `previous-release-tag.sh`. Its absence from the latter is why no openssh release ever listed a moved
  ingredient — the appcast's `<sparkle:version>` folded `p2` and found a baseline; the notes generator's
  own numeric comparison didn't, and silently found none.

### A new upstream links upstream's own notes

A `-mavericks.1` exists to deliver someone else's changes, so its notes must say where to read them —
naming the new version is not enough. **Every port repo carries `build/upstream-release-notes-url.sh
<upstream-version>`** (in `scripts/` instead, where the repo keeps its scripts there — the swift repos),
which prints ONE URL: upstream's notes for exactly that version (the bare upstream version, `1.102.3`,
not the `-mavericks.N` tag).

- **Shipyard turns it into a `### What changed` bullet; the repo only answers "where".**
  `release-notes.sh` calls this hook through `upstream-notes.sh --url-only`, whose exit code says
  whether a missing link is due (3 = a repackage), absent (4 = no hook) or broken (5 = tags unknowable
  or the hook itself failed) — it decides whether a link is DUE before it even looks for the hook, so
  a repackage never needs one to exist. Only 3 is benign; the generator turns 4 with no declared
  reason, and 5, into a stopped release. A repo not yet calling the generator can still get the older
  standalone `### Upstream` section by calling `sh "$SHIPYARD_SCRIPTS/upstream-notes.sh" "$VER"`
  (no `--url-only`) and appending what it prints (tailscale's `release.yml`).
- **Only for a NEW upstream.** `upstream-notes.sh` links when no *other* `<upstream>-mavericks.*` tag
  exists, so a repackage gets nothing. It decides from the tags rather than the previous release,
  because with parallel lines the previous release can be another line's. A shallow clone or a repo
  whose tags it cannot list gets no section and a warning — never a false "new" — so the notes job
  needs `fetch-depth: 0`.
- **Usually one `printf`.** When upstream addresses its notes by version, that is the whole hook:
  ```sh
  #!/bin/sh
  # Upstream Go's release notes for one version; shipyard's upstream-notes.sh links them.
  set -eu
  printf 'https://go.dev/doc/devel/release#go%s\n' "${1:?usage: upstream-release-notes-url.sh <upstream-version>}"
  ```
  Put the tag shape in the format string (`releases/tag/llvmorg-%s`, `releases/tag/v%s`). Check that
  the URL — and its `#anchor`, if it has one — really exists for the current pin before committing it.
- **Link what a reader can actually read.** A GitHub release page with an empty body is a link to
  nothing: Swift publishes no notes for patch releases, so the swift repos link `CHANGELOG.md` at the
  release tag instead. An upstream with no releases at all links the pinned commit's history
  (ed25519: `commits/<UPSTREAM_COMMIT>` — the hook may read the repo's own pin, since a commit date
  cannot be mapped back to a commit).
- **No hook? Say why, in `INGREDIENTS.md`:** a line `No upstream release notes: <reason>`. That is
  every repo that is its **own** upstream (porthole, macho-tools, shipyard) and a port with no single
  upstream to point at (container-tools bundles six components, each an ingredient). A missing hook
  with no stated reason reads as a repo that never adopted this, and `check-family-conventions.sh`
  fails it — as it fails a hook that exists but is **not committed** (macports-legacy-support's
  `.gitignore` ignores `build/`, so `git add -A` skipped its hook silently; it is force-added, like the
  repo's other `build/*.sh`).
- **A script, not a URL template, because some upstreams cannot be addressed by version.** Tailscale's
  changelog is anchored by *date* (`#2026-08-19-client`), so its hook fetches the page, finds the
  client entry titled exactly `Tailscale v<version>`, and links that anchor. A hook like that: stays
  10.9-safe sh (BWK awk — it runs wherever notes are generated); is tested against a **fixture** of the
  real page, not the network; and when it cannot find the specific entry (no entry for that release,
  page unreachable) prints a less specific but working URL and says why on stderr.
- `gen_appcast.sh` renders `[text](scheme:url)` and `### ` headings for the Sparkle `<description>`;
  write notes links in that form, not as bare URLs.

## Consuming a Mavergreen toolchain + auto-propagation

A repo built WITH another MM product (e.g. the go126 toolchain) pins it in a **file** (not workflow env),
e.g. `components/golang/version`, tracked by a Renovate customManager (`github-releases` on
`Mavergreen/golang`). Renovate bumps the pin; the green-gated build rebuilds the product with the new
toolchain and automerges. A pin on `components/recaulk/version` is tracked by the shared preset; add no
repo-local manager. Two things to wire deliberately:

- **Download the toolchain asset prefix-tolerantly.** golang's cross `.pkg` was renamed `go126-` →
  `golang-` at 1.26.5-mavericks.1. Read the pinned release's `SHA256SUMS` and accept EITHER prefix (try
  `golang-…`, fall back to `go126-…`) so a pin bump across the rename never 404s.
- **Auto-propagation via the shared reusable workflow (dispatch, NOT tag).** A toolchain bump alone does
  NOT auto-cut a consumer release: the consumer's own auto-cut is driven by ITS upstream (N=1), not a
  dependency. To ship the rebuilt product automatically, add a ~10-line caller:
  ```yaml
  on: { push: { branches: [main], paths: [ <ingredient pin files, e.g. components/golang/version> ] } }
  jobs:
    repackage:
      permissions: { actions: write }   # dispatch release.yml — reusable perms can't be elevated by the callee
      uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
      with: { own-upstream-paths: <path(s) meaning a NEW own upstream → N=1, excluded; omit if none> }
  ```
  The reusable workflow decides "ingredient changed and not the own upstream?" and, if so, **dispatches**
  the consumer's `release.yml` via `gh workflow run … -f local_release=true`. It does NOT push a tag: a
  `GITHUB_TOKEN`-pushed tag can't trigger `release.yml` (GitHub's recursion guard), whereas
  `workflow_dispatch` IS `GITHUB_TOKEN`-triggerable. So the consumer's `release.yml` needs a
  `workflow_dispatch` `local_release` input that computes `-mavericks.(N+1)` and **publishes inline** in
  that same run (golang/legacysupport have it via `version.sh local`; dispatch-cut repos must add it —
  the same fix repairs any `release-on-bump.yml` that relies on a pushed tag). CI-only bumps (`.github/**` action
  `uses:`) aren't in the caller's `paths:`, so they never repackage. This automates the `-mavericks.N` axis,
  driven by a dependency instead of a hand-run `local_release`.
- **Name that caller `.github/workflows/repackage-on-ingredient-bump.yml`.** The notes generator reads
  the caller to learn this repo's ingredient pins, and the conventional path wins outright — a repo
  that names it something else falls through to *discovery*, and discovery that finds more than one
  candidate stops the release rather than guessing (an earlier-sorting decoy once reported its own
  paths as the ingredients that moved: confidently wrong notes, the worse of the two failure shapes).
  A candidate is recognised by **naming the reusable workflow on a line that is not a comment** — not
  by a line matching `uses:.*<filename>`, because `uses: >-` with the URI on the continuation line is
  a genuine call that puts the two on different lines, and anchoring on `uses:` read a wired-up repo
  as having no caller and shipped "packaging changes only" over a real libressl bump, at exit 0.
  Existence at the conventional path is only a name: a scaffolded placeholder that calls nothing falls
  through the same content test rather than claiming this repo is wired up when it is not.
- **In a committed-`VERSION` repo, derive the repackage's N from TAGS, not from `VERSION`.** A
  dispatch-cut version is published without being committed back (the tag is minted by
  `action-gh-release` via `tag_name` + `target_commitish`), so reading N from the file recomputes the
  same N+1 on the next ingredient bump and **overwrites that release** instead of cutting the next one.
  Take the highest existing `<upstream>-mavericks.*` tag (needs `fetch-depth: 0`) — idempotent, no
  commit-back. Repos deriving from tags already (`version.sh local`) are fine by construction.
- **Say which ingredient moved.** A repackage exists to ship a new input, so its notes must name that
  input — "rebuilt with the current ingredients (see components/)" tells a reader nothing.
  `ingredient-notes.sh <prev-tag> <pin>...` renders `- **name**: old -> new` for whole-file pins,
  per-key bullets for `KEY=VALUE` pins (literals only — a rewritten `$(...)` is a code change, not an
  ingredient change — and it reports keys that were *removed*), subject + `+N/-M lines` for `*.patch`
  pins (a patch is baked into the product, and a byte count says nothing about one), and a size delta
  for other opaque blobs. A pin under `components/<name>/` is **always** prefixed with its component
  name (`- **golang / REF**: …`), never only when this run happens to be ambiguous: those files share
  one set of key names (`REPO`/`REF`/`DIGEST`/`BASE`), so a bare `REF` bullet that reads fine today is
  silently misattributed the day a second component moves in the same release.
  `previous-release-tag.sh` supplies the baseline (ordering by `lib.sh`'s `ver_cmp`, so 1.102.0 >
  1.98.8 and N=10 > N=9 — **not `sort -V`**, which 10.9's BSD sort does not have: with `-V` the script
  worked in CI and died on the platform the family targets) and
  `ingredient-pins.sh` the pin list — **derived from the caller's own `paths:` minus
  `own-upstream-paths`**, so the repackage trigger and the notes cannot drift. Append the section to the
  notes file and publish that ONE file as both the appcast `--notes-file` and the Release `body_path`
  (an empty Release body is easy to ship without noticing — tailscale did, for every release).
  `check-ingredient-pins.sh` in CI fails a declaration whose globs match nothing. Notes are prose:
  every call site uses `|| true`, but warn on stderr rather than dropping the section in silence.
- **Track every trackable ingredient; document the ones you can't.** An ingredient with neither a
  Renovate customManager nor a written reason is a silent staleness hole — the product ships built from
  an input nobody is watching. Give each repo an `INGREDIENTS.md`: every input baked into the artifact,
  where it's pinned, its Renovate status, and what a bump does. Where no clean datasource exists (a
  rolling URL with no version, a moving `@v1` tag), say so and say what compensates — vendoring plus a
  hash pin keeps builds reproducible even when nothing is watching upstream. Don't invent a fragile
  tracker (scraping a download page for a date) just to fill a cell.

### One copy of a product per build

When two copies of one Mavergreen product are both visible to a build, the build uses only the copy its
pins chose. A product never stacks with another copy of itself. A product that detects a second copy
fails loudly and names the fix; it never picks one silently. A product that bundles another (clang22
ships Recaulk) leads with its bundled copy: its consumers add no include or library path for the
bundled product, and they get newer copies by bumping the bundling product's pin.
Evidence: iterm built with clang22 plus `-isystem /usr/local/mavergreen/recaulk/include/recaulk` while
clang.cfg already added the bundled overlay. The overlays' guarded `#include_next` made the second copy
swallow the SDK's `sys/cdefs.h`, leaving `__BEGIN_DECLS` undefined (2026-11-28).
Revisit trigger: a product legitimately needs two copies of itself visible at once.

## Verifying the fetched upstream (deviation axis)

Upstream source is **fetched by tag at build time, not vendored**. How you verify it depends on what
upstream publishes — pick the strongest available and note the choice:

| Upstream publishes… | Verify by | Example |
|---|---|---|
| a checksum feed/file | fetch that checksum, verify the download against it (frozen by the pinned version) | golang → go.dev `?mode=json` SHA256 |
| signed artifacts | signature/identity (verifies a version that doesn't exist yet) | swift-toolchain → Apple installer signer |
| a git source we clone | pin the **commit digest** and verify the checkout against it | container-tools/tailscale/ed25519 → git-refs |
| a git source a native 10.9 build fetches (no git there) | pin the commit digest **and** the SHA-256 of GitHub's tarball of that commit (`fetch_pinned_source.sh`) | swift → llvm-project, swift, swift-cmark |

Record the resulting digest in `SHA256SUMS` for the record even when the gate is a signature. **Don't
invent a hand-maintained pinned hash when upstream already publishes one** — that's a divergence to avoid.

### Git sources: digest-pin, don't TOFU (and don't hand-roll the clone)

When you build from a **git clone** (not a checksummed tarball or a signed artifact), pin the **commit
digest**, not just the tag — a git tag is mutable, so a tag-only pin trusts it not to move. Use the
shared **`scripts/clone_pinned.sh REPO REF DIGEST DEST`** (bats-tested): it fetches the pinned source
into a shared cache and fails closed unless the checkout is exactly `DIGEST` (moved/forced tag, MITM,
wrong ref all bail). **Do not vendor your own `clone_pinned.sh`** — consume shipyard's.

Renovate keeps `REF` + `DIGEST` in sync with a `git-refs`/`currentDigest` customManager, so a bump
updates both and the pin auto-advances. The pin file carries both, e.g. `components/foo/version`:

```
REPO=https://github.com/acme/foo.git
REF=v1.2.3
DIGEST=<40-hex-commit-sha>
```
```json
{ "customType": "regex",
  "managerFilePatterns": ["/^components/[^/]+/version$/"],
  "matchStrings": ["REPO=(?<packageName>\\S+?)\\.git\\s+REF=(?<currentValue>\\S+)\\s+DIGEST=(?<currentDigest>[0-9a-f]{40})"],
  "datasourceTemplate": "git-refs" }
```

There is deliberately **no separately-maintained artifact hash** (`golden.sha256`) and **no manual
on-box "bless" step**: the commit digest *is* the reproducibility pin, Renovate bumps it, and a
per-bump characterization/fingerprint of the *built* output only blocks merges without a shippability
signal (see the auto-merge intent above — fix runtime regressions in `-mavericks.2`).

### Git sources a 10.9 build fetches: the commit's tarball, by SHA-256

A build that runs natively on 10.9 without the Command Line Tools has no git, so `clone_pinned.sh` is
not available to it. It fetches **GitHub's tarball of the pinned commit** with
**`scripts/fetch_pinned_source.sh REPO DIGEST SHA256 DEST`** (bats-tested): the tarball is cached,
verified against the pinned SHA-256 (fail closed; a mismatch prints the SHA-256 it got), and DEST is
replaced by a fresh extraction of it, with a `.mavergreen-source` stamp, so a build that patches the
tree starts from upstream's bytes every time. `--url REPO DIGEST` prints the tarball's URL.

The SHA-256 is the one hash here Renovate cannot move: it moves the commit, and the repo carries a script
that writes the hash after checking, with git where git is, that the tarball holds exactly the commit's
tree (swift's `scripts/pin-source-tarballs.sh`). A bot runs it on the bump's own branch, so the bump still
merges on green: swift's `.github/workflows/pins-bot.yml`, on pushes to `renovate/**`. Its first job, with
`contents: read` only, fetches the tarballs and computes and checks the pins: upstream's bytes are read
there, never run, and never beside a token that can write. Its second job, which touches no upstream
byte, writes the checked values, commits them with `GITHUB_TOKEN` and pushes to the branch. (That rule
is about the bot's own two jobs. The build it starts, below, runs with `release.yml`'s own permissions,
as every push to the branch already does: swift's grants `contents: write` workflow-wide and its
checkouts keep the token. Narrowing that is `release.yml`'s own work, not the bot's.) A
`GITHUB_TOKEN` push starts no workflow, so that job then **dispatches** `release.yml` on the branch
(`workflow_dispatch` is `GITHUB_TOKEN`-triggerable, as the repackage path above relies on), and that
run's `build` is the required check on the new head; `gitIgnoredAuthors` in the repo's Renovate config
keeps the bot's commit from marking the branch as someone else's. Until the bot has run, the build fails
at the fetch, naming the pin. GitHub's generated archives have been byte-stable (the same SHA-256 from
10.9's curl and a modern Mac's); if they ever change, the fetch fails rather than build other bytes.

## Sparkle updater

- **An update of a large pkg can sit forever after it has installed** (Sparkle 1.27.3, measured
  2026-10-18 updating clang22-cross on Golden Gate). The privileged helper runs
  `installer -verboseR`, whose output goes to an 8 KB socket nothing reads, so a long install's
  output fills it and installer blocks on its last write. Check the receipt
  (`pkgutil --pkg-info <identifier>`); if it shows the new version, quit the updater's Autoupdate
  process (no sudo needed), and installer exits at once. No fix is coming to the Sparkle updaters,
  since the flag day retires them; the Engine that replaces them must never leave installer's
  output unread.
- Every product ships a Sparkle updater `.app` that **must not link the product it updates** (self-update
  circularity — assert with `otool -L`). EdDSA-signed; private key is the `SPARKLE_PRIVATE_KEY` secret.
- **`SPARKLE_PRIVATE_KEY` is an ORGANIZATION secret, visible to every public Mavergreen repo: a new repo
  sets nothing.** It keeps being listed as a per-repo setup step; it is not one. A private repo gets it
  empty, on the org's free plan, though
  `gh api repos/Mavergreen/<repo>/actions/organization-secrets --jq '[.secrets[].name]'` lists it all
  the same: so check the repo is public (see "Creating a family repo"). Never add a
  repo-level secret of the same name: it shadows the org one, so a key rotation would miss that repo.
- **An updater's identity is derived, never chosen.** From the product's registry line (`<short>
  <pkg identifier> <repo>`), `product-name.sh` derives the bundle id `<pkg identifier>.updater`, the app
  `Library/Application Support/Mavergreen/<short>-updater.app` (installed under `/`), the
  update-check LaunchAgent `<pkg identifier>-updatecheck` (plist `<label>.plist`), and the feed
  `https://github.com/Mavergreen/<repo>/releases/latest/download/<short>.xml`.
  `mavericks_add_updater_app(PRODUCT <short> …)` builds the app with that bundle id and feed and refuses
  `NAME`, `BUNDLE_ID` and `FEED_URL`. Its CMake target and the app it builds are both `<short>-updater`,
  and the bundle id is also the updater's defaults (prefs) domain: product code that launches the
  updater, names its app path or reads its defaults takes them from `MAVERICKS_UPDATER_TARGET` and
  `MAVERICKS_UPDATER_BUNDLE_ID`, which `mavericks_add_updater_app` sets in the caller's scope (or from
  `product-name.sh`), and never hardcodes them. `stage_product.sh --updater-app` stages it, refuses one built with
  another identity, and refuses `--appcast`, `--app-dir` and `--agent-label`.
  `sign_and_appcast.sh --product <short> --feed-dir dist` writes the feed as `dist/<short>.xml`, and
  `publish-release.yml` attaches it with the other assets, publishing only after every upload, so
  `/latest/` always has it. There is no `appcast.xml`: every release carries `<short>.xml` for every
  updater its pkgs install, and `release-assets.sh` refuses the retired name. A product with no updater
  has no feed, and its manifest's `appcast` is empty. Conformance's `updater` and `feed` checks hold
  what ships to all of it.
- **The updater builds with clang22 on every host, Linux and Mac alike, through the same function.**
  Pin clang22 in `components/clang22/version` (a Renovate `github-releases` manager on
  `Mavergreen/clang-22`); its Linux archive is verified against that release's own `SHA256SUMS`, so
  the version is the only pin. `CL="$(sh "$SHIPYARD_SCRIPTS/fetch_clang22.sh" components/clang22)"`
  prints the toolchain root for this host, fetched, verified and cached:
  - Linux: the pinned `linux-x86_64` archive, verified against the release's `SHA256SUMS`.
  - A Mac: the `clang22-cross` pkg, through stevedore, until clang-22 merges.
  - Mac OS X 10.9: the `clang22` pkg, since `clang22-cross` does not run there and 10.9 has no
    AArch64 backend, so x86_64 only.
  - Either Mac: an installed `clang22-cross` (`clang22` on 10.9) at the pinned release.
  An updater-only configure sets `MAVERICKS_REQUIRE_APPLECLANG OFF` before `include(Mavericks)`. The
  AppleClang gate is per configure, not per target, and it stays for every other caller. Configure once
  per arch through `MavericksToolchain.cmake` with:
  ```sh
  -DCMAKE_OBJC_COMPILER="$CL/bin/clang" -DCMAKE_OBJC_COMPILER_TARGET=<arch>-apple-macos<floor>
  -DCMAKE_OBJC_FLAGS=--no-default-config -DCMAKE_EXE_LINKER_FLAGS=-fuse-ld=lld
  ```
  x86_64 is at 10.9 and arm64 at 11.0. CMake's own compiler checks need these flags on Linux. Merge the
  two apps with `lipo-merge-tree.sh` under `LIPO="$CL/bin/llvm-lipo"`, and give the compat guard
  clang22's `OTOOL`, `LIPO`, `NM` and `STRINGS` off macOS. shipyard's own updater is built this way by
  `tests/lib/build-updater.sh`, in `release.yml`, in `ci.yml` and on Linux.
  A product does none of this itself: it calls
  ```sh
  app="$(sh "$SHIPYARD_SCRIPTS/build_updater.sh" --product <short> --display-name "<name>" \
    --confirm-title "<title>" --confirm-body "<body>" --pubkey updater/ed25519_key.pub \
    --version "$VERSION" --clang22-pin components/clang22 --arch x86_64 [--arch arm64] \
    --generic-icon --out-dir "$OUT")"
  ```
  which configures shipyard's `updater/product` project per arch, merges, and prints the `.app`. The
  arches are the product's decision; arm64 is built on Linux or a modern Mac, not 10.9.

  `mavericks_add_updater_app` gives the updater `--no-default-config` (clang22's `clang.cfg` would add
  Recaulk and libc++ to it) and `-fuse-ld=lld`. Given one arch and a deployment target, it also gives it
  `--target=<arch>-apple-macos<floor>`. So the updater's compile and link lines are the same on every
  host. The function refuses any other LLVM clang, and a compiler target that disagrees with the
  configure's arch and floor. An updater still configured with AppleClang builds as before, with a
  warning naming this rule, until its product moves to clang22.
- **The updater is `LSUIElement`, so the silent probe is invisible from launch: no Dock icon and no
  focus change;** only `--user` and the post-install alerts become a normal app (`mav_foreground()`)
  and come forward, before they show any UI. Revisit: a 10.9 Sparkle install from an `LSUIElement`
  host that hangs, fails authorization, or opens its dialogs behind other windows.
- **Pane-hint mode tells a pane "no update" from "couldn't check".** With `PANE_HINT_KEY <key>`,
  a found update writes the version to `<key>` and no update removes it; either also writes
  `<key>CheckedAt`, an `NSDate`, in the same defaults domain (the updater's bundle id). An abort, an
  error or the watchdog writes neither and exits 1, so a pane reads a stale or missing `<key>CheckedAt`
  as "couldn't check". `SULastCheckTime` proves nothing: Sparkle 1.27.3 writes it when a check starts.
  Without `PANE_HINT_KEY` nothing changes: no marker, and every check exits 0. The flag-day Engine's
  `outdated --plist` supersedes the marker. Revisit: the flag day retires the Sparkle updaters.
- `mavericks_add_updater_app()` self-fetches the Sparkle framework at configure time; signing/appcast use
  the shared `sign_and_appcast.sh`. **The signer is per-host, and signing may run on Linux.** With no
  `--signer` it takes `ed25519-sign` and `ed25519-verify` from the ed25519 release `ed25519.pin` names,
  verified against that release's `SHA256SUMS`: the `linux-x86_64` tarball on Linux, the `.pkg` (read by
  stevedore, no `pkgutil`) elsewhere. A pin older than the first release with a tarball fails on Linux,
  naming the asset. `assert_update_trusted.sh` reads pkgs with stevedore too, so the whole signing step,
  trust check included, runs on either host.
- **The app's `Info.plist` is refreshed on every build**, from the configured
  `<short>-updater-Info.plist`, by a target the updater depends on. The version lives only there, not
  in the executable, so when the copy ran only on relink, a rebuild at a new `VERSION` in the same
  build directory kept the old one and re-offered the release it was built from
  (`tests/updater_rebuild.bats`).
- **The signing key never meets a command line or a trace.** A public repo's Actions logs are public,
  and GitHub masks only the *literal* secret: a trace, a slice or a re-encoding goes out as-is.
  `sign_and_appcast.sh` feeds the key to `ed25519-sign -f -` with `printenv SPARKLE_PRIVATE_KEY |`, so
  the shell never expands it — neither `ps` nor `sh -x` can show it — and
  `tests/sign_and_appcast_key.bats` runs it under `sh -x` and fails on any 16-character piece of the
  key. In anything of your own: never put `$SPARKLE_PRIVATE_KEY` in a command, not even
  `[ -n "$SPARKLE_PRIVATE_KEY" ]` (a trace prints it — use `printenv SPARKLE_PRIVATE_KEY | grep -q .`),
  and never decode, slice, or write it anywhere. Until 2026-09-10 the key was an argv to
  `ed25519-sign -s`, beside a comment saying it never was.
- **Every signing run proves its logs don't carry the key — before publishing.** A signing product's
  `release.yml` calls `scan-for-key.yml` between the job that signs and `publish-release.yml` (the
  snippet is at the top of that workflow): it fetches this run's finished job logs and scans them,
  plus the files about to be released, for every 12-byte window of the key's secret half as raw
  bytes, hex, and standard/url-safe base64 at each byte alignment (`scan_for_key.py`, which reports
  where, never what). A hit stops the release; the key must then be treated as public. The job runs
  under `always()` (plus the publish condition): a run that fails *after* signing left public logs
  written while the key was in use, and they are scanned too — swift-runtime's first org-key bridge
  stopped on a missing notes file right after signing, and without `always()` nothing would have
  scanned it. It is a
  separate workflow because reading logs needs `actions: read` and a called workflow can't ask for
  more than its caller grants — adding it to `publish-release.yml` would break every product's
  publish. `publish-release.yml` instead looks for the scan's record on any signed release
  (`require_key_scan.sh`) and **refuses to publish** without it; `check-family-conventions.sh` fails a
  repo whose workflows sign without calling `scan-for-key.yml`, so the gap shows on a PR first.
- **A signature must satisfy the clients ALREADY INSTALLED — checked before the appcast exists.** A
  Sparkle client verifies against the `SUPublicEDKey` of the updater it has, which came from the pkg
  the feed offered last time: not the repo's `.pub`, and not the key the new pkg ships.
  `ed25519-sign`'s self-check can't see a mismatch (it checks against the public half of the key it
  was handed), so `sign_and_appcast.sh` runs `assert_update_trusted.sh` after signing: it reads the
  new pkg's `SUFeedURL`, fetches that live feed's enclosure pkg, and `ed25519-verify`s the new
  signature against *that* pkg's updater key (`updater_pubkey.sh` reads a pkg's key and feed). No
  appcast is emitted on a refusal. A first release (feed 404) is checked against the new pkg's own
  key; a feed that can't be *read* fails closed rather than pretend to be a first release.
  - **Changing a product's key** (e.g. moving to the org-wide key): ship the new `.pub` in a **bridge
    release signed with the OLD key** — the check passes and says the next release needs the new
    key — then switch `SPARKLE_PRIVATE_KEY` after it publishes. Swapping key and secret together
    fails the check, because every installed updater would reject that release. Only a deliberate
    decision to strand installed clients passes `--allow-key-change`, and the workflow must say why.
- **A menu/systray "Check for Updates" MUST launch the updater via LaunchServices, not fork+exec.** Run
  `/usr/bin/open "/Library/Application Support/Mavergreen/<short>-updater.app" --args --user`, NOT
  `NSTask`/`exec.Command` on the executable inside `Contents/MacOS`. Sparkle's package install runs its
  privileged helper via `AuthorizationExecuteWithPrivileges`, which needs a LaunchServices session; a
  fork+exec'd host has none, so the install dies with `SUSparkleErrorDomain 4005` /
  `errAuthorizationInternal (-60008)` (or hangs).
  The updater itself relaunches with `--user` through `NSWorkspace`, never `NSTask` — the caller must too.
  `--user` = interactive check; the daily LaunchAgent uses `--background` and is unaffected (it never
  runs a privileged install).
- **The Sparkle comparison version must be dotted-numeric AND monotonic — the shared derivation makes
  it so; never hand-roll it per product.** `SUStandardVersionComparator` only totally orders `X.Y.Z.N`,
  and it reads the `-mavericks.N` suffix (or any stray letter) as EQUAL — so a same-upstream repackage
  would be invisible to auto-update ("you're up to date"). The human string (`9.9p2-mavericks.3`) stays
  in `<sparkle:shortVersionString>` / `CFBundleShortVersionString`; the *compared* value
  (`<sparkle:version>` / `CFBundleVersion`) is derived to a numeric-only form by **both**
  `scripts/gen_appcast.sh` and `MavericksSparkle.cmake`, which MUST stay identical (a mismatch means the
  updater silently believes it's current). The derivation, in order:
  - `-mavericks.N` → `.N` (the packaging axis);
  - a **monotonic** in-version patch letter → `.` — the only one in the family is OpenSSH-portable
    `X.YpZ` → `X.Y.Z` (`p2` is *newer* than `p1`, so `9.9p2` → `9.9.2` is order-preserving, and
    `9.9p2 < 9.10p1` stays `9.9.2 < 9.10.1`);
  - the result must be purely dotted-numeric, or the appcast step **fails closed**.
  Most upstreams need no special case: semver (`1.26.5`), bare date (`20260727`), and self-upstream
  dates/semver are all already dotted-numeric — variable length is fine (a date is one component, semver
  three). Only a **letter** needs a rule, and openssh's `pN` is the family's first.
  - **Adding a new non-numeric upstream shape:** put the transform in the shared derivation (both files,
    identically) — never in a product's build, or the appcast and the updater's `CFBundleVersion` drift.
    Fold in a separator ONLY if it is monotonic (a higher suffix = *newer*, like `pN`). A **non-monotonic**
    prerelease suffix (`-rc1`, `beta` — the suffix means *older* than the release) must NOT be dot-joined
    (`1.2.3rc1` → `1.2.3.1` would sort ABOVE `1.2.3`); leave the fail-closed check to force an explicit
    decision (e.g. map the prerelease into a lower band like `1.2.2.9001`). The fail-closed gate is the
    point — it catches exactly the "compares EQUAL / compares backwards" bugs before they ship.

## App icons (forced decision — no unopted placeholders)

Every shipped app — **including the Sparkle updater** — must make an EXPLICIT icon decision.
`mavericks_require_icon(TARGET t ICNS <path>)` and `mavericks_add_updater_app(… ICON <path>)` both
FATAL at configure time if the icon is missing OR is a **registered placeholder** — its sha256 is
listed in shipyard's `scripts/placeholder-icons.sha256`. The one way to ship a generic/
placeholder icon is the explicit opt-in `-DMAVERICKS_ALLOW_GENERIC_ICON=ON` (or `ALLOW_GENERIC`).

This gate exists because an agent-generated solid-colour stand-in once shipped in a product as if it
were real artwork, waved off as a "minor" follow-up. **If you generate a placeholder icon, register
its sha256 in `placeholder-icons.sha256`** in the same change — then the product cannot build a
release until real artwork (a different hash) replaces it, or someone opts in on purpose. Both icon
entry points call the shared `mavericks_reject_placeholder_icon`, so neither the main-app nor the
updater path can smuggle one through.

**Porthole presets' vendor icons.** A preset never ships its app's icon; it names where the user's
Mac gets it: `ICON_URL` (a vendor-hosted PNG, fetched at install) and `ICON_GLOB` (the icon's path in
the vendor's package, extracted from the app's container). Vendors move these, so each preset repo
calls `preset-icons.yml@v1` with its conf on push and on a weekly schedule; its
`check-preset-icons.sh` fails when `ICON_URL` stops serving a PNG or `ICON_GLOB` matches nothing in
the vendor's newest package.

**A preset records what its accepted icon was, so a change is noticed and a replacement judged.**
1Password's `ICON_URL` began redirecting, then 404'd, and the check stayed red for 11 days with no
record of what the old icon looked like; the Wayback Machine had only its redirects. So when you
choose an icon, run `check-preset-icons.sh --accept CONF` (`--search-back N` also looks in the last N
versions the preset shipped, from the apt pool) and commit the lines it prints:
- `ICON_URL_FINGERPRINT`: sha256, difference hash, size and colour.
- `ICON_URL_SOURCE`: the closest icon in the vendor's package, or `none ...` when the web icon is
  another design.
- `ICON_URL_ARCHIVE`: a Wayback Machine capture, recorded only once its bytes match.
These are derived data and links, never the vendor's PNG. Each run then warns, naming the accepted
icon, on a redirect, new bytes, a substantial change, or an icon unlike the package's. The job
summary shows the accepted and current icons side by side, and the fetched icon is kept as an
artifact. A recorded source or archive that no longer holds the accepted icon fails: a wrong record
is worse than none.

## SDK pinning (checked on what ships)

**Every Mach-O we compile that is installed on anyone's Mac records a PINNED SDK, never the runner's:**

| Slice | Records | SDK comes from |
|---|---|---|
| x86_64 | minos 10.9, sdk 10.9 | `fetch_sdk.sh` (MacOSX10.9.sdk) |
| arm64 | minos 11.0, sdk 11.3 | `fetch_sdk.sh --arch arm64` (MacOSX11.3.sdk) |

This covers every toolchain's host slices too (clang22's and the cmake product's arm64 slices). The pins and the rule live in exactly one place, `scripts/sdk-pins.sh`.

**Fetch-only SDKs** are pinned by version beside the build targets: `shipyard_sdk_versions` lists every
fetchable SDK, `shipyard_sdk_pin_version <ver>` gives its pin, and `fetch_sdk.sh --version <ver>` fetches it with
the same cache and checksum check. A fetch-only SDK (every listed version but 10.9 and 11.3, for Longboat
to offer) is no arch's build target, so `shipyard_sdk_rule` never accepts it. Each pin records where its sha256 came from: the mirror's published
digest, or a cross-check against a second mirror when the first publishes none.
Revisit trigger: a family product needs a fetch-only SDK as a build target.

**An SDK product's short name** is `sdk` and its version with dots as hyphens, lowercased: 10.9 is
`sdk10-9`, 11.3 `sdk11-3`, 26.1 `sdk26-1`, 10.4u `sdk10-4u`, and its pkg identifier is
`dev.mavergreen.longboat.<short name>`. `shipyard_sdk_short` is the one place that rule lives;
anything naming an SDK product calls it.

**Why:** a 2026-09-24 audit of every family release found builds that go through `mavericks-clang`, the
Go wrapper or an explicit sysroot recorded 10.9, while plain CMake builds with AppleClang silently linked
the runner's SDK (26.5). That included every Sparkle updater and every arm64 slice in the family, and
nothing noticed: the compat guard read minos and never the SDK. Linking the runner's SDK lets a post-10.9
declaration compile and fail only on the target, and a Linux host has no runner SDK at all. So the family
needs one policy for both hosts.

**How a build complies:** configure through the shipyard presets (`mavericks-x86_64` / `macos-arm64`),
or pass `-DCMAKE_TOOLCHAIN_FILE=<shipyard>/MavericksToolchain.cmake`. That sets the pinned SDK, the
arch and the deployment target **before `project()`**, one arch per configure. A build that calls the
compiler itself passes `-isysroot "$(sh "$SHIPYARD_SCRIPTS/fetch_sdk.sh" --arch <arch>)"`. A repo that
ships `fetch_sdk.sh` (in a toolchain's `libexec/`, e.g.) ships `sdk-pins.sh` and `mavericks_fetch.sh`
beside it; without `sdk-pins.sh` it exits 2 naming the missing file.
`include(Mavericks)` fails a configure off 10.9 whose `CMAKE_OSX_SYSROOT` is not the pinned SDK.
Linux builds both arches: the toolchain file selects Darwin and the configured arch, and the
compiler is clang22's Linux archive with `ld64.lld` (`--target=arm64-apple-macos11.0 -fuse-ld=lld
--ld-path=<clang22>/bin/ld64.lld` for arm64, with `--no-default-config`; arm64 C++ and Objective-C++ also
`-nostdinc++ -isystem <SDK>/usr/include/c++/v1`, the 11.3 SDK's own libc++ headers; see "arm64 is built
on Linux").
A 10.9 host (x86_64 only) pins too, because Xcode 6.1+ defaults to the 10.10 SDK
there: the toolchain file uses the same fetched pin and never asks xcrun, so a 10.9 build is the
same with or without the Command Line Tools (vision area 18 A; swift-gg found the old xcrun probe
running ten times in one ninja build, 2026-10-18).

**The SDK stays as Apple shipped it, on every host.** `fetch_sdk.sh` never converts the 10.9 SDK's
`MH_DYLIB_STUB` libraries to `.tbd`. Stubs are the one form every family linker reads: lld reads both
forms, but CLT 6.2's ld64-241.9 can't read `.tbd`. Stubs are also the one form that links to the same bytes
everywhere: lld orders a `.tbd`'s exports by name and a stub's in export-trie order, so the two forms give
different symbol tables. It used to convert wherever tapi existed, which meant only on a modern Mac, so
that host alone linked C differently from 10.9 and Linux (measured 2026-10-13). The cost is that Apple's
ld from Xcode 15 on warns once per stub it reads, but the family links with lld. The pinned SDK is never
modified (clang22's `setup-sdk` verifies the tree against the archive). Restoring Apple's framework links
over byte-identical copies (some mirrors' archives flatten them) is the only change `fetch_sdk.sh` makes,
and it changes no file's content. Swift needs an `SDKSettings.json` that Apple's 10.9 SDK lacks (swiftc reads the SDK version only from the JSON), so with
`MAVERICKS_SDK_SETTINGS_JSON=1` `fetch_sdk.sh` prints a sibling, `<cache>/with-sdk-settings-json/MacOSX10.9.sdk`:
symlinks to the pinned SDK's entries plus that file (`shipyard_sdk_settings_json`, the three keys LLVM's
`DarwinSDKInfo` needs). The 11.3 SDK ships its own, so the opt-in is a no-op for arm64. The sibling is
interim until `setup-sdk` accepts the file in the pinned SDK. A cache key for the
fetched SDK covers `fetch_sdk.sh` as well as `sdk-pins.sh`, so a change to what the fetch produces never
restores a stale SDK.

**Where it is enforced:**
- **At package time, on everything the release contains (the gate).** `artifact-facts.sh` emits a
  `macho` fact for every Mach-O slice in every pkg payload and shipped tarball, and conformance's
  `sdk-pin` rule checks each one. Check 21 already makes every pkg-building repo run conformance.
- **Right after each build (early feedback).** The compat guard checks each slice against its arch's
  rule. `MAVERICKS_ALLOW_ARCHS` gives the exact arch set (`mavericks_assert_binary_compatible` passes
  `CMAKE_OSX_ARCHITECTURES`).

**Exemptions are declared, never implicit:**
- Prebuilt third-party files and build-only files that are never installed go under INGREDIENTS.md
  `## Conformance deviations` as `- sdk-pin:<glob>: <reason>`. The glob matches the path in the pkg
  payload, or the path inside the archive for a shipped tarball. It cannot contain a space (write `*`
  for one, as in `Application*Support`) or a colon. A bare `- sdk-pin: <reason>`, with no glob,
  excuses the rule for **every** file in the release: use it only when that is what you mean.
- The compat guard honours the same globs at build time. It matches each glob against the path exactly
  as its command line gives it, and reads INGREDIENTS.md from `MAVERICKS_DEVIATIONS_ROOT` (default: the
  current directory; `mavericks_assert_binary_compatible` passes `CMAKE_SOURCE_DIR`). **Write each glob
  with a leading `*/`**, as in `- sdk-pin:*/lib/libswiftCore.dylib: <reason>`, so that one glob matches
  both the payload path and the staged or build path the guard sees. `*` spans `/`.
- An excuse covers the minos/SDK rule only. The guard still checks the file's arches and its post-10.9
  imports and its Objective-C sends (by list, or measured when opted in). A malformed entry fails the guard, as it fails packaging.

**A vendor's prebuilt C++ archive may carry its own C++ runtime.** The family allows one libc++abi per
process, the system's. Before linking a prebuilt `.a` that holds C++ (rusty_v8's V8, say), check it
with `llvm-nm` for `___cxa_throw` or `___gxx_personality_v0`. If it defines either, do one of three
things: strip those members from the archive, rebuild it against the family runtime, or declare
`- cxxabi:<path>: <reason>; exit: <how it goes away>`. The link will not tell you: codex-cli shipped
two runtimes in 0.161.0-mavericks.1, and the only signal was an accidental duplicate symbol against
Recaulk, which clang-22 22.1.8-mavericks.12 removed by linking Recaulk last. Artifact conformance's
`cxxabi` check ("One C++ runtime per process", under "Artifact conformance") catches such a binary
in a pkg it reads, unless the binary is stripped. It does not read a binary fetched from another
release at build time, which is how codex-cli's two-runtime `codex-code-mode-host` arrives.
- Sparkle 1.27.3 is exempt **by content**: `sdk-pins.sh` lists the sha256 of its three Mach-O files, so
  only the exact pinned bytes pass.

**Known limits, stated rather than hidden:**
- **A kext records no version load command.** It is checked for arch only (x86_64), and its build must
  pass the 10.9 SDK.
- **A static archive's members compiled against the 10.9 SDK may record sdk `n/a`,** because the pinned
  SDK has no SDKSettings.json (only the opt-in sibling does). They must match minos, and `n/a` is accepted for x86_64
  `OBJECT` files only (the 11.3 SDK ships SDKSettings.json, so arm64 members must record 11.3).
- **A static archive built natively on 10.9 records no version at all.** 10.9's own clang (pre-Xcode 7)
  writes no version-min load command into a `.o`, only into what it links. So an x86_64 `OBJECT` that
  records neither minos nor SDK is accepted. Every modern toolchain writes one, so only a 10.9-era build
  produces that absence.

## Rosetta: none, CI included; x86_64 runs on 10.9

**The family is getting rid of Rosetta before Apple does.** macOS 28 removes it. The maintainer's
rule: **no new use of Rosetta, in a build or in a test, on a developer's Mac or on a CI runner.**
x86_64 code runs in exactly two places: natively on a 10.9 box, and in the mavericks-vm guest of the
acceptance job (see "Acceptance on real 10.9", below), which is the family's high-fidelity on-target
test. A translated run on an arm64 runner is lower fidelity than either: it is not 10.9's kernel,
libSystem or frameworks, so it proves less than the guest does and adds a dependency the family is
removing.

**A test of the shipped x86_64 product belongs in the acceptance job.** Whatever a test asserts by
executing the product (it starts, its defaults, what its own tools read), assert it in the guest,
against the INSTALLED product, in the script the acceptance job runs. The same test on a modern host
runs its static half and SKIPs (77) the half that executes.

**A test decides "cannot execute x86_64 here" from the host's CPU, never by trying.** GitHub's arm64
macOS runners have Rosetta installed, so a probe that runs the binary and SKIPs on "Bad CPU type"
silently runs it translated there. Ask the hardware: `sysctl -n hw.optional.arm64` is `1` on Apple
Silicon, including inside a translated process, whose `uname -m` says `x86_64`. The sysctl is absent
on 10.9 and on Intel Macs, so absent on Darwin means a native x86_64 host; off Darwin (a Linux job),
nothing executes a Mach-O, so the executing half SKIPs there too.

**A build step that runs translated** (an x86_64 code generator, a host tool, a stage-0) has an
arm64-native alternative that produces the same output; find it. A Rosetta dependency need not spell
`arch -x86_64` anywhere: an Apple Silicon build whose `make` executes x86_64 host tools it compiled runs them
translated without saying so where a gate can read. nodejs removed exactly this kind by building its
gyp host toolset for arm64 (`CC_host`/`CXX_host` set to Apple's clang, the build machine's SDK); V8's
`mksnapshot` does not execute target code, so its output stayed byte-identical to the native 10.9
build's. It guards the result with `tests/rosetta-free-test.sh`, as golang does with
`tests/rosetta-free-guard.sh`.

**Existing uses are debt, declared until they are gone.** A repo that still runs something
translated declares it in `INGREDIENTS.md` under `## Conformance deviations` as
`- rosetta:<scope>: <what runs translated>; exit: <where it moves>`, and check 25 refuses an
undeclared spelled use. The exit for a test use is the acceptance job's guest, now, not "before macOS
28"; the exit for a build use is its arm64-native alternative. A new `rosetta:` declaration is not a
way to add a use: it needs the maintainer's explicit OK, and its reason names why neither the guest
nor a native alternative can serve yet.

**Inventory:** list every declaration family-wide with `grep -h '^- rosetta:' */INGREDIENTS.md` across
the family's checkouts, or read check 25's output. When the inventory is empty, make any Rosetta use a
hard failure, not just an undeclared one.

**Parity:** the native 10.9 leg never uses Rosetta, because it already targets and runs x86_64.

## Acceptance on real 10.9

**Every product that ships a `.pkg` is installed and run on real 10.9 before it publishes.** Check 29
(see the family-conventions checks table, further below) enforces that the job exists and that publish
waits for it; what the job covers is the convention below, not a check.

**The job.** A job in `.github/workflows/release.yml` whose steps run `uses: Mavergreen/mavericks-vm@v1`
(any job name today: `vm-test`, `on-mavericks`, `e2e`; the flag day renames them all `on-target`). It
installs the run's OWN pkg(s) in the 10.9 guest, which has no Command Line Tools, and exercises them.
The publish job (the one calling `publish-release.yml`) lists it in `needs:` directly. Publish can
only need jobs in its own workflow, so the job is in `release.yml`: either the `uses:` is among its
own steps, or it calls a LOCAL reusable workflow (`uses: ./.github/workflows/<file>.yml`, claude-code's
`on-mavericks`) whose own steps run it. A job elsewhere that release.yml does not call does not count,
and neither does a remote reusable workflow (`owner/repo/…@ref`), which check 29 cannot read. A job
that runs only on publishing runs (`if:` publish, as container-tools' `on-mavericks` does) still
satisfies it, since publish needs it.

**What the job covers, at least:**

- the run's own pkg installs with `sudo installer -pkg … -target /`, its postinstall included;
- every executable the pkg ships runs, at least `--version` or an equivalent;
- the smoke is keyed to the version the job installed: it asserts the installed manifest's version
  equals it, so a 10.9 box with an older install fails for the right reason;
- the job's own smoke and guest tests fail on 77; `run-repo-tests.sh` keeps treating 77 as a skip;
- the repo's own tests run, where it has any: `cp -R "$SHIPYARD_SCRIPTS" .shipyard-scripts` on the
  runner, then `SHIPYARD_SCRIPTS=$PWD/.shipyard-scripts sh .shipyard-scripts/run-repo-tests.sh` in
  the guest.

openssh's `on-mavericks` is the model: download the dist artifact, install the pkg, run
`tests/smoke-mavericks.sh` in the guest, fail on 77, and publish needs it.

**Known traps on stock 10.9:** there is no `python3`; `git` is a CLT stub, so no `git ls-files`; and
a test that needs arguments only ctest passes must exit 77 without them, not 1, since
`run-repo-tests.sh` runs every `tests/*.sh` bare. The `mavergreen` helper is
`/usr/local/bin/mavergreen`, not under `/usr/local/mavergreen/bin` (longboat's first VM run, 2026-10-19).
`otool`, `lipo`, `nm` and `strings` are CLT stubs there too: export clang22's `llvm-otool`, `llvm-lipo`,
`llvm-nm` and `llvm-strings` as OTOOL, LIPO, NM and STRINGS, which the compat guard and shipyard's
Mach-O scripts read (clang-22's first VM run, 2026-10-19).

**Required on main.** The job is a required status check on main. `setup-family-repo.sh settle`
requires the repo's `required (<stem>)` gates and its conventions job (when a caller exists), and
`audit-repo-settings.sh` flags a main whose required checks lack the job's check name (its `name:` if
set, else its job id; `<caller> / <called job>` for a local reusable workflow). A required check
that is SKIPPED passes on GitHub. That is harmless here: the `required` gate fails when a job it
needs fails, so the VM job's failure fails the PR.

**Declared, never silently skipped.** Under `INGREDIENTS.md`'s `## Conformance deviations`:

- `- on-target: <reason>` (bare) stands in for the job, and is the only thing that exempts a repo from
  check 29. Legitimate where the guest cannot be the target: real hardware (magic-trackpad2's kext
  drives a physical trackpad), a library proven through its consumers (recaulk), or tooling whose
  10.9 break its consumers' own 10.9 jobs find quickly (shipyard, whose on-target tests the maintainer
  runs by hand from `tests/maintainer-tests`). Otherwise it is
  a to-do and says so, with its exit: `- on-target: no 10.9 acceptance job yet; exit: a vm-test job
  that installs and runs the pkg`.
- `- on-target:<part>: <reason>` declares one gap in the job's coverage. `<part>` is one word, with no
  space, colon or glob character, naming what stays untested in the guest; `deviations.sh` refuses a
  glob (`- on-target:*: …`) loudly rather than read it as the bare form (container-tools: `docker-vm`, since Fusion cannot nest inside QEMU;
  `menubar-gui`, its menu-bar app's GUI). It does not exempt the repo: the job still has to exist.

**Revisit** when the flag day renames the jobs to `on-target`: check 29 can then ask for the name, and
the audit can stop inferring the check name from the job.

## Artifact conformance (checked at package time)

The conventions gate constrains the REPO. `check-artifact-conformance.sh` constrains what comes OUT,
and runs at package time — before publish, where the artifacts exist.

**It runs on any host.** It reads Mach-O through `LIPO`, `OTOOL` and `NM` (default `lipo`, `otool`
and `nm`). Off macOS, and on a 10.9 box without the Command Line Tools, export clang22's, and the
stream aborts naming whichever is missing:

```sh
CL="$(sh build/fetch-clang22.sh)"
export LIPO="$CL/bin/llvm-lipo" OTOOL="$CL/bin/llvm-otool" NM="$CL/bin/llvm-nm"
facts="$(sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" "$DIST" "$VER")"
printf '%s\n' "$facts" | sh "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"
```

It exists because every piece was already checked in isolation — the compat guard reads binaries,
`set_install_floor` stamps a floor, `sign_and_appcast` signs, `publish-release` checksums — and
**nothing asserted they agree with each other**. A release whose `.pkg`, appcast, checksums and tag
disagree is incoherent however it was built.

| Axis | Checked |
|---|---|
| Itself | `.pkg` / appcast / tag versions match; the enclosure names a published asset at its real length, and points into THIS release |
| Neighbours | every `.pkg` of one release agrees on the version; **variants agree about their ingredients** |
| Siblings | the version has the shape of the scheme `## Versioning` declares (`<upstream>-mavericks.N` with none; see "Versioning"); pkg identifier, top-level bundle identifiers and launchd Labels under `dev.mavergreen.*`; installed files only where the family installs, with a manifest and the base component first (see "Install layout and identity", below); a product archive declares the 10.9.5 floor; every shipped Mach-O slice records its arch's pinned SDK (see "SDK pinning"); no shipped Mach-O carries or loads a second C++ runtime (below) |

**This constrains outputs, not methods.** Products here build in genuinely different ways — a Go
toolchain, a boot2docker iso, libswiftCore, an openssh — and making those look alike would buy
uniformity by inventing a bespoke "kind" per product. If a check can only pass by changing *how* a
product is built rather than *what it emits*, it is the wrong check.

**Every Go binary is built with `-trimpath`.** Conformance reads the Go build info of every Mach-O in
a pkg or archive, any arch, and fails one that does not record `-trimpath=true`: without it Go stamps
`CGO_*` flags and host paths into the binary, so the same source builds different bytes on the 10.9
box and on Linux (tailscale's did, 2026-11-24), and build equivalence cannot hold. The fix is
`go build -trimpath` or `GOFLAGS=-trimpath`; `- go-trimpath:<install-path glob>: <reason>; exit: <how
it goes away>` excuses a binary that cannot be rebuilt so yet, and a bare form or an all-wildcard glob
is refused. A build info the reader cannot parse fails too. **Revisit when** Go stops stamping host
paths without `-trimpath`, or a family Go binary needs its host paths for a reason that outweighs
equivalence.

**Structure matters more than it looks.** A product archive (`Distribution`) declares an install
floor; a component package (`PackageInfo`) cannot — a floor belongs to a product archive — so its
minimum lives in the appcast instead. `go126-cross` is exactly that: it TARGETS 10.9 but RUNS
on 11.0+, so demanding 10.9.5 of it would be wrong.

**Record what a variant was built FROM.** `sh "$SHIPYARD_SCRIPTS/build-info.sh" dist/build-info-<variant>.txt
key=value …` at package time, and ship it as a release asset. Conformance compares any key appearing in
more than one variant, except those that are *supposed* to differ (`variant`, `arch`, `prefix`, `pkg`,
`identifier`).

This exists because **artifacts cannot answer the question**: `go126`'s `.pkg` carries the CA
bundle and the legacy-support shim, and `go126-cross`'s legitimately does not (apps it builds look at
`go126`'s prefix). "Both variants used the same shim" is a claim about *inputs*, which no payload
inspection can settle — so the build writes it down rather than a checker guessing later. It also means
a user can read what a release was made from.

**Deviations are declared in `INGREDIENTS.md`, with a reason, scoped to a filename glob:**

```markdown
## Conformance deviations

- version:upstream-swift-*.pkg: mirrored verbatim from swift.org, so the version is upstream's own
```

Scoping is the point: swift-toolchain republishing swift.org's `.pkg` must not license the
build-support tarball it *does* build to drift. An unscoped deviation quietly covers artifacts nobody
meant to excuse.

**The same block, and the same parser (`deviations.sh`), covers twelve of the family-conventions
checks, under thirteen names** — name the check and scope it to the file: `registry-read:<path>` (check
16), `msc-template:<path>` (check 17), `shipyard-cmake-only:<path>` (check 18), `rosetta:<path>`
(check 25, "Rosetta", above), `renovate-path:<path>` (check 26) and `unpinned:<path>` (check 28), `packager:<path>` (check 35) and
`macos-runner:<workflow file>:<job>` (fleet's `macos-runner-declared`), the last two refusing a wildcard; and, for the whole repo, `artifact-conformance` (check 21), `product-layout` (checks 23 and 24), `pkg-builder-library` (checks 21, 24 and 29), `staged-by:<library>` (check 23 only) and a
bare `on-target` (check 29, "Acceptance on real 10.9", above). `on-target:<part>` is the one scoped
form no check acts on: it records a gap in the 10.9 job's coverage, and `deviations.sh` refuses a glob
there, so it can never pass for the bare form. Check 15's `comments` is the exception: the gate reads
it with its own pattern, not `deviations.sh`, and refuses any scope. All of these are gate-only.
`artifact-facts.sh` puts every entry on the fact stream, and `check-artifact-conformance.sh` consults
only its own checks' names there, so it neither rejects these entries nor checks them against
anything a pkg carries. No `explain` entry or id list describes any of them; this paragraph and the
checks table are the record. An entry with no reason **fails** regardless of which check declares it:
an exception without one is indistinguishable from drift.

**Vendored upstream trees.** `- vendored:<path>: <component>: <reason>` declares `<path>` an
unmodified upstream tree committed as plain files: pinned by `components/<component>/version`, which
names its `TREE_SHA256`, and refreshed only by the script that writes that pin. Every gate that scans
tracked files skips it, through the one helper `scripts/lib/vendored.sh` (comments, host declarations,
shell portability and each content scan of the family-conventions gate), and that gate fails a
declaration whose path is not a tracked directory or whose component names no `TREE_SHA256`. A
vendored file is never edited: a change to upstream goes in a patch applied at build time, or upstream.
Revisit: a vendored tree needs a local edit.

Beyond the gate and the artifact checker, `ingredient-notes.sh` reads `unlinked:<pin path>[:KEY]`
("Release notes", above): a moved pin with no change notes to link. It is the one kind whose scope
may end in `:KEY` (uppercase, as the pin's assignment spells it), because a release-notes link
belongs to a pin, the file plus its KEY; `deviations.sh` refuses a `:KEY` on any other kind, where it
could never match and would excuse nothing in silence, and refuses an `unlinked` with no scope or `*`.

**One C++ runtime per process (`cxxabi`).** Two copies of libc++abi in one process each keep their own
exception and type-info state, so a throw that passes from one to the other is not caught, or
terminates. `artifact-facts.sh` reads every shipped Mach-O, archives member by member (a member that is not Mach-O, such as an rlib's `lib.rmeta`, is skipped), with
`macho-cxxabi.sh`, and emits two facts: `cxxabi-defines <artifact> <path> <arch> <symbol>
<visible|hidden>` for each C++ runtime symbol (`scripts/cxxabi-machinery.txt`) a slice defines beyond the
allow-list, and `cxxabi-loads <artifact> <path> <arch> <load path>` for each libc++abi it loads other
than `/usr/lib/libc++abi.dylib` or libcxx22's `libc++abi.1.dylib`. Conformance fails either, once per
path. Hidden definitions count: codex-cli's `bin/codex-code-mode-host` carried a whole libc++abi as
private externals, and it is still a second runtime.

- **The allow-list is what the pinned Recaulk defines.** `cxxabi-allowlist.sh` reads `lib/librecaulk.a`
  of the release `scripts/recaulk.pin` names (Renovate bumps it), so a back-fill Recaulk adds is allowed
  the day the pin moves. It is fetched only when a slice defines machinery. The two pointer-catch
  vtables (`__ZTVN10__cxxabiv119__pointer_type_infoE`, `__ZTVN10__cxxabiv129__pointer_to_member_type_infoE`)
  are allowed only hidden, as `librecaulk.a` links them; a visible one is a runtime's, which only libcxx22's
  `libc++abi.1.dylib` may define, by declaration.
- **A deliberate copy is declared**, scoped to the installed path:
  `- cxxabi:<glob>: <reason>; exit: <how it goes away>`. The failure message prints the line to add.
- **Grandfathered paths warn.** A `cxxabi <repo> <path>` line in `scripts/conventions-grandfathered`
  (the path as the facts spell it, spaces as `%20`) turns that path's failure into a `::warning::` for
  that repo, known from `$GITHUB_REPOSITORY` (see "Grandfathered findings", below). Linking libcxx22, or
  declaring the copy, retires the line.
- **Revisit** if Recaulk starts exporting the pointer-catch vtables visibly from the programs it links
  (each such program then fails until declared), or if a product needs a second runtime that no
  path-scoped declaration can describe.

**A product moving its build host proves equivalence with the tool (`build-equivalence`).** Run `sh "$SHIPYARD_SCRIPTS/build-equivalence.sh" [--repo DIR] A B`, where A and B are each a flat pkg or a staged payload tree, and `--repo DIR` is the directory whose `INGREDIENTS.md` supplies the entries (default `.`). A pkg's paths are relative to `/`, and each component's install scripts compare under `.pkg/<component identifier>/scripts/`; its PackageInfo and Distribution are not compared. The readers are the pinned clang22's `llvm-nm`, `llvm-otool` and `llvm-lipo`: `NM`, `OTOOL` and `LIPO` override them, else an installed clang22 or clang22-cross, else the tool fetches shipyard's pin with `fetch_clang22.sh`. It pairs files by path and compares two levels: `bytes` (the contents or the file mode differ; a mode difference prints `mode: A <octal>, B <octal>` beneath it) and `interface` (a Mach-O or archive whose exports, imports, linked dylibs, install name, rpaths, deployment target, SDK or section names differ). A `meta` difference (a symlink target or the executable bit) and a path in only one build (`only-a`, `only-b`) are never excusable. The product declares what remains in `INGREDIENTS.md`, under `## Conformance deviations`: `- build-equivalence:<glob>: <reason; revisit: ...>` excuses `bytes` differences on the matching paths, and `- build-equivalence-interface:<glob>: <reason; revisit: ...>` excuses `interface` differences too (and `bytes`). A glob is a shell `case` pattern over the normalised path relative to the install root, with `*` matching `/`: a `-<16 hex>.` in a file name reads `-H.` (`lib/libstd-H.rlib`), and in symbols rustc's `_rust_metadata_<crate>_<hash>` (1 to 16 hex digits, unpadded; the hash follows the last underscore) reads `_rust_metadata_<crate>_H`, LLVM's `_anon.<32 hex>.<n>` reads `_anon.H.<n>`, and LLVM's per-build `.llvm.<decimal>` suffix on any symbol reads `.llvm.N`; it cannot name a path holding a space or a colon (`deviations.sh` reads the glob as `[^ :]*`), so spell such a character `?` or `*`. A bare form, or a glob of nothing but wildcards, is refused. A broad `build-equivalence-interface:` glob excuses every interface change under it, so name the files it means. An entry that excuses nothing in the comparison **fails** as `unused`, so a fixed cause forces its entry out and each revisit trigger is mechanical. Crate-hash and legacy Rust symbol-hash normalisation can merge symbols from two versions of one crate, and `.llvm.N` two LLVM-promoted locals of one name; that is accepted. Revisit it when the weekly recurring reproduce check is designed (it calls this same tool), or when a difference arises that two levels cannot express.

**A Linux move of an autoconf product diffs config.h against a native 10.9 configure and pins it.** A
cross configure cannot run its test programs, so each run-time check falls back to a guess, and nothing
fails: openssh's Linux move changed rpl_malloc/realloc/calloc, wtmp, `/proc`, `HAVE_DEV_PTMX` and
`BROKEN_ONE_BYTE_DIRENT_D_NAME`, and the build host's libraries leaked GSSAPI and Ubuntu's xauth into it
(2026-12-07). So the move runs configure natively on 10.9 once, diffs that `config.h` against the Linux
one, and settles every difference: a cache variable (`ac_cv_*=…`) where configure takes one, and
`sh "$SHIPYARD_SCRIPTS/pin_config_h.sh" config.h MACRO=VALUE|MACRO=undef...` after configure for the
rest. `pin_config_h.sh` fails, leaving `config.h` as it was, when configure no longer writes a pinned
macro in either form, so a pin cannot outlive the check it settled. The native `config.h` goes in the
move's evidence, and build-equivalence (above) is still run. Revisit when the 10.9 guest can run
configure's test programs during a Linux build (an exec-in-guest wrapper), which removes the guessing.

**A truncated fact stream fails.** The two scripts run as a pipeline
(`artifact-facts.sh dist "$v" | check-artifact-conformance.sh`); a pipeline's exit status is its LAST
command's and no workflow sets `pipefail`, so the producer dying does not fail the step — it just
cuts the stream short, and every check here is a "stay quiet when there are no records" check. So
`artifact-facts.sh` ends a successful run with an `end-of-facts` record and the checker refuses a
stream that lacks it (no deviation can excuse that one, since deviations are emitted early enough to
survive a truncation); a deliberate give-up emits `abort <reason>` first, so the operator reads why.
A dist with an empty `RELEASE_NOTES.md` once printed "conformance: ok" while its appcast described
other notes and pointed at another release's file — one added `exit 1` had switched the whole
conformance layer off in the 8 repos that run it.

**The general rule, because this bites anywhere, not only here: never let a fallible producer's exit
status travel through a pipe you rely on.** POSIX `sh` has no `pipefail` and GitHub's default `run:`
shell is `bash -e {0}` — errexit *without* pipefail — so a producer that dies upstream of a pipe
neither fails the step nor announces itself; it just makes its output shorter. Either **capture and
check** before consuming (`x="$(producer)" || abort …; [ -n "$x" ] || abort …`, which is why
`artifact-facts.sh` does not write `render-notes | shasum`: that would digest sha256-of-empty and
pass) or **end the stream with a sentinel** the consumer refuses to do without. A check that can go
quiet without going red is not a check.

## Standalone archive

**A release that publishes a product `.pkg` also publishes `<short>-<version>-macos-<arch>.tar.gz`**
(`<arch>` is `universal`, `x86_64` or `arm64`, as the product ships): one top directory
`<short>-<version>/` holding the product's tree, beside each app the product has (as
`<short>-<version>/<Name>.app`, a `bin/` link into it relative), without a manifest, an updater, a
LaunchAgent or install scripts. Unpacked anywhere, it needs nothing else from Mavergreen. Drydock
shipped it first (0.6.3), and a user outside the family confirmed it works for them.

**The archive is the primary artifact, and the pkg is derived from it** (ruling 2026-11-23). The
derivation is three declared steps and nothing else, so what separates the two forms can be read
without building either:

1. **Drop the bundled requirements.** `packaging/<short>.standalone-bundled` has one `SHORT PATH` line
   per requirement the archive carries in its tree (PATH relative to `<short>-<version>/`); the pkg
   leaves each out, with any directory that leaves empty. An empty list bundles nothing.
2. **Keep `requires`.** Every bundled SHORT must be one of the product's `requires`, since the pkg
   installs that product instead of carrying it; the same `--requires` go to the derivation and to
   `stage_product.sh`.
3. **Add the pkg-only paths**, `--pkg-only SRC=DEST`, where the archive has nothing: an uninstall
   hook that names the install location, say.

- **Archive first, then the pkg.** Stage the tree and its apps in a root holding nothing else and
  archive it with `sh "$SHIPYARD_SCRIPTS/stage_standalone.sh" ROOT SHORT VERSION ARCH dist/<archive>`.
  Then `sh "$SHIPYARD_SCRIPTS/stage_pkg_from_archive.sh" --repo . --requires <each> [--pkg-only
  SRC=DEST]... dist/<archive> packaging/<short>.standalone-bundled STAGED_ROOT` runs
  `check-standalone-archive.sh` on the archive and goes no further unless it passes, has
  `derive_pkg_tree.sh` make `STAGED_ROOT/usr/local/mavergreen/<short>/`, and puts each app back at
  `Applications/<Name>.app`, its `bin/` link absolute again. `STAGED_ROOT` is what `stage_product.sh
  --stage` and `build_component_pkg.sh --root` take, as before. `derive_pkg_tree.sh [--requires
  SHORT[>=FLOOR]]... [--pkg-only SRC=DEST]... STANDALONE_TREE BUNDLED_LIST OUT_TREE` also runs alone;
  a bundle that is not a declared requires, a bundled path the tree lacks, or a pkg-only path the tree
  already has fails, and a failed run leaves no output. codex-cli is the worked example.
- **New adopters go archive-first; a product already shipping pkg-first converts at its next
  release.** Until then pkg-first keeps working: `stage_standalone.sh STAGED_PKG_ROOT ...` reads the
  root `stage_product.sh` filled for the pkg, leaving out the manifest, the updater, its LaunchAgent
  and anything else staged outside the tree, and naming what it left out. `artifact-facts.sh` emits a
  `standalone-flow <archive> archive-first|pkg-first` fact, archive-first when the repo declares
  `packaging/<short>.standalone-bundled`; conformance names a pkg-first archive and does not fail it
  yet. **Revisit** when a product's pkg cannot be reproduced unchanged by the derivation (static
  dependencies linked into its binaries, say): that product declares it, and the rule is reopened
  rather than bent.
- **A script in the archive never names `/usr/local/mavergreen`**, not in a comment, not in a
  fallback. It finds its own files from its own location, and a bundled sibling product relative to
  the tree, so the one script runs from wherever the archive is unpacked and from the pkg's install
  location alike. codex-cli's finding: `check-standalone-archive.sh` reads a comment or a fallback as it
  reads any other line, and a fallback to the product's own install location is a self-reference.
- **The bytes repeat.** `stage_standalone.sh` runs on Linux, 10.9 or modern macOS. Entries are sorted,
  stamped at `source-date-epoch.sh`'s time, root:wheel where the tar can say so (10.9's bsdtar 2.8
  cannot, and it says so), and gzipped without a name or time. The reproducible archive is the
  Linux-built one: 10.9's bsdtar 2.8 can neither record root:wheel nor leave out pax ctime. A `bin/`
  link is resolved within the staged root, absolute or relative; one landing in
  `Applications/<Name>.app` becomes `../<Name>.app/...`, and one that resolves nowhere fails.
- **AppleDouble files are refused, never stripped.** `stage_standalone.sh` fails on a `._*` file in the
  tree or a staged app, `check-standalone-archive.sh` on a `._*` entry, and `fetch_product_pkg.sh` on a
  pkg whose Payload holds one, each naming the first.
- **Nothing in a payload is group- or world-writable.** `build_component_pkg.sh` clears group and world
  write on every entry but a symlink, keeping setuid and setgid (macfuse ships setuid helpers), and
  makes the payload root 0755, so a umask-002 stage (Ubuntu's default) cannot make the installer chmod
  `/` group-writable; `build-equivalence.sh` counts a mode difference as `bytes`.
- **Judged by `check-standalone-archive.sh`**: the one top directory; no manifest, updater, launchd job,
  pkg scripts or AppleDouble entry; no symlink, `#!` script or text file naming `/usr/local/mavergreen`; every
  Mach-O's loads, rpaths and install name under `/usr/lib`, `/System`, `@rpath`, `@loader_path` or
  `@executable_path`. `--run`, on a Mac that runs the arch natively, starts each `bin/` entry with
  `--version` from a relocated copy. `artifact-facts.sh` runs it on every `*-macos-<arch>.tar.gz` in
  the dist (a `standalone` fact); conformance fails a refused archive, and a product pkg with no
  archive beside it (check `no-standalone`). The publish step's `SHA256SUMS` lists every asset.
- **Standalone means no install of the product itself; its requires stay dependencies.** Given the
  pkg's `mavergreen.plist` (`--plist`, which `artifact-facts.sh` passes, and `stage_pkg_from_archive.sh`
  writes from its `--requires`), scripts and text files may
  name `/usr/local/mavergreen/<require>`; naming the product's own prefix never passes (a relocation
  bug), nor does a Mach-O load, rpath or install name into any Mavergreen prefix. Documentation
  (`share/man`, `share/doc`, `share/info`, `README*`, `LICENSE*`, `NOTICE*`, `CHANGELOG*`) and Mach-O
  strings naming a prefix only warn; configuration a program reads keeps failing. The release notes
  name the products the archive requires.
- **Text that names a prefix on purpose is declared, path by path.** `- standalone-text:<archive-path
  glob>: <reason>` under `## Conformance deviations` turns a script's or text file's findings (a
  self-reference, an undeclared dependency, any `/usr/local/mavergreen` naming) into warnings for the
  archive paths it matches, relative to `<short>-<version>/` (Go's
  `src/crypto/x509/root_keychainunion_darwin*.go` names the CA bundles that programs built by the
  toolchain read at run time). It never excuses a Mach-O load, rpath or install name, a symlink, or an
  updater, manifest, launchd or AppleDouble finding; an entry that excuses nothing in any standalone
  archive of the release fails as unused, and a bare form or an all-wildcard glob is refused. The
  checker reads `--repo DIR` (default `.`), which `artifact-facts.sh` sets to the repo root, passing
  `--defer-unused` so that unused entries are judged across the release.
- **A dylib whose absolute install name is load-bearing is declared, path by path.**
  `- standalone-install-name:<glob>: <reason>` lets a matching dylib keep an install name outside the
  system and `@` prefixes only when that name is the file's own pkg install path, as libcxx22's
  `libc++abi.1.dylib` keeps `/usr/local/mavergreen/libcxx22/lib/libc++abi.1.dylib` so a process loads one
  libc++abi; any other name still fails. The glob is in pkg terms (`*/libcxx22/lib/libc++abi.1.dylib`)
  or the archive's own; loads and rpaths stay findings, and unused entries, bare forms and all-wildcard
  globs fail as `standalone-text`'s do. Revisit: Drydock's C++-runtime checker ships, and the archive
  check calls it instead.
- **A single static binary where the product allows it**, which a user can drop into `/usr/local/bin`
  or anywhere; otherwise the directory is the unit.
- **The release notes describe the archive, from the archive.** `release-notes.sh --standalone
  dist/<archive>` writes a `### Standalone archive` section: the file name, that it unpacks anywhere with
  no installer and no root, its `bin/` commands (up to five, then a count) and apps, and that it has no
  updater. Pass it where the archive exists; without it the notes say nothing about one.
  `RELEASE_NOTES.md` is generated, and the gate refuses one written by hand.
- **Adoption is grandfathered.** A `standalone <repo> <short>` line in `scripts/conventions-grandfathered`
  turns the missing archive into a `::warning::`. Seeded 2026-11-22 with every registered product but
  Drydock's; `MAX_STANDALONE` in `tests/check-family-conventions-7-test.sh` is the ceiling. A repo
  deletes its line in the change that adopts the archive: at the product's next release or its
  Linux-runner conversion, whichever comes first.
- **Where a standalone form is meaningless** (a kext, a system extension, a launchd daemon, SDK or data
  products, presets), declare `- no-standalone[:<short glob>]: <reason>` under `## Conformance
  deviations`. Declaring it while also publishing an archive for that product fails.
- **Revisit** when a product cannot be relocated without patching upstream, or when the Mavergreen
  CLI's design reaches how it fetches products.

## Install layout and identity

**Every product owns exactly one directory, `/usr/local/mavergreen/<product>/`.** What installed a
file is readable from its path; an upgrade replaces the directory wholesale, so a file the newer
payload stopped carrying is gone rather than left behind (Installer itself never removes one); and
uninstall is complete. Commands and manpages are still found without the user doing anything.

```
/usr/local/bin/mavergreen                  the helper; the only family file in /usr/local/bin
/etc/paths.d/mavergreen                    /usr/local/mavergreen/bin and /usr/local/mavergreen/sbin
/etc/manpaths.d/mavergreen                 /usr/local/mavergreen/share/man

/usr/local/mavergreen/
  bin/  sbin/  share/man/man*/             link farm; written only by the helper
  <product>/                               owned by one pkg; its preinstall removes it on every upgrade
    mavergreen.plist                       the manifest
    bin/ sbin/ lib/ libexec/ share/ etc/   the product's own layout
  var/<product>/                           state that survives an upgrade; uninstall removes it
  var/mavergreen/selections/<group>        which member owns the group's bare names
  var/system-replace/<product>/            system files saved by system-replace, and its marker
  .base/<version>/                         the staged helper, removed by the base postinstall
  .base/installed-version                  the helper version last installed
```

**Discovery is one family link farm on the path, never links in `/usr/local/bin`.** `path_helper`
reads `paths.d` for every login shell, identically on 10.9 and modern macOS, and a farm of our own
can never collide with Tigerbrew, MacPorts-in-`/usr/local` or hand-built software. The cost:
already-open shells, launchd jobs, GUI apps (IDEs) and CI steps never run a login shell and do not
see it, so they use the absolute path, `/usr/local/mavergreen/bin/<cmd>` — on a macOS runner, `install@v1`
adds that directory to `$GITHUB_PATH` for the job. Reconsider if a real user workflow cannot be made to work
through `paths.d` plus absolute paths.

Everything in a product's `bin/`, `sbin/` and `share/man/man*/` is exported by default; `--exclude
<path in the tree>` keeps one out (shipyard excludes `bin/cmake`, `bin/ctest` and `bin/cpack`, so
only its `shipyard-*` launchers reach the farm; the cmake product excludes those bare names too).
An entry ending in `/` excludes that directory: everything under it stays out of the farm
(`--exclude share/man/man3/`), and a sibling sharing its prefix, such as `share/man/man3x/`, does not.

**A product's pre-uninstall hook** is a fixed path in its tree,
`<product>/libexec/mavergreen/pre-uninstall` — no manifest key, and never a symlink (the helper
refuses one outright, unread: the payload is ours, so a hook is never legitimately a link).
`mavergreen uninstall <product>` runs it, by its own shebang, before system-restore, unlink or any
removal, with `MAVERGREEN_ROOT` set to the helper's root (`/` by default) and `MAVERGREEN_PRODUCT`
set to the product; stdin, stdout and stderr are inherited, so it may prompt. Exit 0 lets the
uninstall proceed; anything else stops it before anything is removed, naming the hook's path and
its exit status. A real Ctrl-C at that prompt delivers `SIGINT` to the hook and the helper together
(they share the terminal's process group); the helper ignores its own copy while the hook runs, so
it survives to see the hook's signal-killed exit status (above 128) and reports the uninstall as
cancelled rather than failed. The hook decides what applies to that root — the helper never skips
it for a non-`/` root — so work that only makes sense on the running system starts
`[ "${MAVERGREEN_ROOT:-/}" = / ] || exit 0`. Like any tracked script it is host-declared on line 2,
and it exits 0 when it has nothing to do.

### Short names: the registry

**Every product has a short name, registered once, family-wide, in shipyard's
`scripts/product-names`** — one line, `<short name> <pkg identifier> <repo>`. It names the product's
directory and is what people type (`mavergreen select go go126`), and the registry is the only place
uniqueness can be checked: `product-name.sh check` refuses a duplicate name, a duplicate identifier,
a name outside `[a-z0-9-]` (it becomes a path in a preinstall's `rm -rf`), a name the layout reserves
(`var`, `bin`, `sbin`, `share`, `mavergreen`, `system-replace`, `base`), an identifier outside
`dev.mavergreen.*`, and `dev.mavergreen.base`, which is the helper's component. The helper refuses the
reserved names too, so a hand-made manifest cannot reach them. Many short names may
share a repo (`clang-22` ships `clang22` and `libcxx22`). `check` also refuses a name ending `-cross`
("a product is never named *-cross; one toolchain targets every arch"), except one listed in
`scripts/retiring-cross-names`, the registered pairs awaiting their family's merge. That list only
shrinks: a family's merge removes its line there and in `scripts/product-names` together, and it is
empty when zig merges. `check` also refuses a row without a
repo, and, in a line repo (`<product>-<digits>`), an identifier other than
`dev.mavergreen.<product>.<short name>`. Every lookup — `identifier`, `repo`, `updater-bundle-id`,
`agent-label`, `updater-app`, `feed`, and `shorts <repo>` — refuses a reserved or malformed name even
where a hand-edited registry lists it. **A registered tree path can be a contract.** `ca-certs` is
registered ahead of its repo, and its tree path
`/usr/local/mavergreen/ca-certs/etc/openssl/certs/ca-certificates.crt` is a contract, which nothing
in code enforces: ca-certs installs its bundle exactly there, root-owned, and leaves out any root the
running Mac's admin trust settings deny for TLS. golang-127's keychain-union patch (`0008`) already
lists that file among the roots it trusts; golang-126's patch lists only its own bundle and the system
paths, not this one. That's a union with the keychain, in which a
keychain deny vetoes a root found anywhere, not a search order. The family's rule for trust on a Mac
is that every consumer reaches the keychain's verdict: a consumer that can read the keychain takes
its verdict, and the bundle serves those that can't.
**Adding a product means adding its line there and pushing shipyard**:
`render-manifest.sh` reads the registry beside it and refuses an unregistered name, so the product
cannot package until it builds with a shipyard release that carries its line. Anything packaged separately is a product of its own (`libcxx22`).

### The manifest (`<product>/mavergreen.plist`)

Written by `stage_product.sh`, never by hand. Anything that wants to know what is installed — the
helper, conformance — globs `/usr/local/mavergreen/*/mavergreen.plist`, so a product that is gone
has nothing left to prune.

| Key | From | Notes |
|---|---|---|
| `identifier` | the registry | the pkg receipt; not a flag, so it cannot disagree with the registry |
| `name` | `--name` | display |
| `product` | `--product` | the short name; must equal the tree's directory name |
| `group` | `--group` | defaults to `product` |
| `line` | `--line` | empty for a product with one line |
| `version` | `--version` | |
| `appcast` | the registry | the product's feed (`product-name.sh feed <product>`) when it stages an updater, else empty; `--appcast` is refused |
| `exports-exclude` | `--exclude`, repeatable | tree-relative paths kept out of the farm; an entry ending in `/` excludes that directory |
| `replaces` | `--replaces /abs/path=tree/path`, repeatable | system-replace, below |
| `outside` | **the stage itself** | every file or link staged outside the tree, collapsed to its enclosing `.app`, `.kext`, `.prefPane`, `.plugin`, `.bundle`, `.framework` or `.jdk` |
| `generated` | `--generated REL`, repeatable | files the product creates at install time outside its tree, which no payload carries (a preset's materialized viewer app); same shape rules as `outside`, never required to exist |

`outside` is read from whatever is staged when the manifest is rendered, which is why
`stage_product.sh` renders it last, after the updater is staged. Every scalar value must read back
exactly as written, or rendering fails: a manifest quietly missing its `name` is worse than a failed build.

### Groups, lines and selection

Every product belongs to a **group** (by default, just itself) and may declare a **line**. A line
member always exports `<cmd>-<line>` (`go-126`; a manpage gets the line before its section,
`go-126.1.gz`). A group's bare names (`go`, `gofmt`) belong to the member the group has
**selected**, and to nobody else — a member with no line that is not selected exports nothing, so
the members of a multi-member group each declare a line.

- **Installing never takes a selection.** The first member linked into a group with no selection (or
  whose selected member is gone) is selected; installing a second leaves the first selected.
- **`unlink` never changes a selection.** Every upgrade's preinstall runs it, and re-selecting there
  would flip `go` to another line on every upgrade of the selected one; the postinstall's `link`
  puts the bare names back.
- **`select` moves it.** Besides `select`, and a `link` into a group with no selection or whose
  selected member is gone, **only `uninstall` changes a selection**: uninstalling the selected
  member selects the one member left, if exactly one is, and otherwise clears the selection for the
  user to choose.
- **A name owned by another group is an error, never an overwrite.** `link` and `select` refuse,
  naming the owner — and refuse a farm path that is not the helper's link at all.

Ownership is derived from each link's target, not recorded, so there is no database to drift: the
selection files are the only state the link farm depends on (system-replace keeps its own, under
`var/system-replace/<product>/`). A product with one line is a group of one, so adding a
second line later is a new product joining the group, not a rename. Reconsider when a group's
members need different bare names selected independently (one line's `go` with another's `gofmt`).

### The helper: `mavergreen`

POSIX `sh`, 10.9-safe. Every command takes `--root <volume>` (default `/`), and the install scripts
pass Installer's target volume rather than assuming `/`; with any other root it never runs
`launchctl`, and it forgets receipts on that volume only.

| Command | Does |
|---|---|
| `link <product>` | creates its `<cmd>-<line>` links, and the bare names if it is (or becomes) selected; idempotent |
| `unlink <product>` | removes every farm link into it; never changes a selection |
| `select <group> [<product>]` | prints the selection, or moves it: the group's bare links swap to that member |
| `list` | one line per installed product: short name, group, line (`-` for none), version, `selected` |
| `check` | dangling farm links, links into a directory with no manifest, a manifest whose `product` is not its directory, missing links, system-replace drift — each on stderr, non-zero on any. scripts/assert-installed-shipyard.sh runs it |
| `uninstall <product>` | below |
| `system-replace <product>` / `system-restore <product>` | below |
| `slim status\|on\|off` | shows or sets whether installed products are thinned to this Mac's arch (default on for an x86_64 Mac, off on Apple Silicon); `on` slims every installed product now; `off` restores nothing and names the products to reinstall. A Mac only |
| `slim apply <product>` | thins that product's `slim-host` files now (see "The toolchain: one product, default target 10.9 x86_64"); every postinstall calls it |
| `version` | the helper's version |

**`uninstall`** first refuses, exit 1 and nothing removed, while another installed product's tree (a directory under the prefix holding a `mavergreen.plist`) holds a symlink that resolves into this product's tree, relative or absolute and even if its target is missing; it prints why, then one `sudo mavergreen uninstall <dependent>` line per dependent product. Links inside the product's own tree never count. Then it runs the tree's `libexec/mavergreen/pre-uninstall` hook, if there is one, by its
own shebang, with `MAVERGREEN_ROOT`/`MAVERGREEN_PRODUCT` set and stdin/stdout/stderr inherited; a
hook that is a symlink, that exists but is not executable, that exits non-zero, or whose parent path
resolves outside the target volume stops uninstall before anything is removed, naming the hook's
path and its exit status (a status above 128 -- including one from a real Ctrl-C at the hook's own
prompt, which the helper survives on purpose -- is reported as cancelled, not failed). Then it runs
`system-restore` if the product
has replaced system files, and **stops there if that fails**, removing nothing: the manifest
survives, so a retry can finish the restore. Then it unlinks; removes each `outside` and `generated` entry (a `generated` entry that does not exist is not an error) — a file or link, or a whole bundle directory (`.app`,
`.kext`, `.prefPane`, `.plugin`, `.bundle`, `.framework`, `.jdk`), unloading a launchd job first when the
root is `/`; never a
plain directory, and never an entry that is empty, absolute, ends in `/`, has an empty, `.` or `..` segment or lies under
`usr/local/mavergreen/`; removes the tree and `var/<product>`; never removes an entry, the tree
or `var/<product>` when its parent directory resolves (through symlinks) outside the target volume; re-selects (above); and forgets the
receipt. Past the restore it is **best-effort-then-fail**: every step runs, each failure is reported,
and it exits non-zero at the end — neither a silent success nor a half-uninstall that stopped at
the first error.

### System replacement (10.9 only)

A product that makes a sensible drop-in for a system tool declares it: `--replaces
/usr/bin/ssh=bin/ssh` (openssh is the first). The product's own pkg never touches system files. A
separate, payload-free **System Replace** pkg (`package-system-replace.sh`, identifier
`<product identifier>.system-replace`) does, by running `mavergreen system-replace <product>`, and
fails unless the product is installed.

- **10.9 only.** On modern macOS `/usr/bin` is on the sealed system volume, so the helper reads the
  target volume's version and refuses, saying why. That is the OS forbidding it, not a parity
  failure. Reconsider when a modern-macOS use appears that does not need to write the system volume.
- **Files and symlinks only**: a real directory on either side — the system path or the tree path
  — is refused.
- **Everything is validated before anything changes** — each entry's shape (the key absolute, the
  value tree-relative, no `.` or `..`), that the target exists in the tree, and that no path saved
  once has since changed (that one says to run `system-restore` first). Then each original is saved
  under `var/system-replace/<product>/` and replaced by a link into the tree.
- **`system-restore` puts back what was saved**, and never clobbers: a path that is no longer our link
  is reported and its saved original kept. The saved state is cleared only when everything came
  back. `check` reports any replacement that has drifted.

### The base component, `dev.mavergreen.base`

**Every product archive carries the helper, as the component `dev.mavergreen.base`, listed first**,
so any single product installs on a clean box. `set_install_floor.sh` adds it — built by
`build-base-component.sh` from the packaging shipyard's own copy of the helper, and versioned with
that shipyard — checks that it came out first, and refuses `--identifier dev.mavergreen.base` for the
product itself. First, for its postinstall: Installer lays down every payload before running any
postinstall, then runs the postinstalls in Distribution order, so a base listed first has installed
or upgraded `/usr/local/bin/mavergreen` before the product's postinstall runs it (a product's
*preinstall* runs before the base's payload lands, so it uses the helper only if one is already
installed). The product postinstall also falls back to the newest helper staged under `.base/`.

**A product over 4 GiB ships as several components in one archive**, since a component's BOM records
its total size in 32 bits. `set_install_floor.sh` takes `--component` once per component, in order,
after the base. The first carries the product identifier, `mavergreen.plist` and the scripts; each
further one is a part, `<identifier>.part-<N>` from N = 2, script-free, with a payload disjoint
from the others and unregistered with the helper. `mavergreen uninstall` forgets the parts'
receipts with the product's.
Revisit trigger: 10.9's installer is shown to accept a component over 4 GiB.

**The base never downgrades.** Its payload is only staged, under `.base/<version>/`; its postinstall
installs the helper and the `paths.d`/`manpaths.d` entries only over a missing helper, a missing or malformed
`installed-version`, or an older one, compared numerically (`1.0.10` is newer than `1.0.9`), and
removes the staged copy either way. An old product installer run on a box with a newer helper keeps
the newer helper. Reconsider if Installer turns out to refuse or mis-order a shared component across
product archives.

### `stage_product.sh`: the one way to get install scripts

Stage the product's files under `<stage>/usr/local/mavergreen/<product>/` (and anything the OS
dictates elsewhere), then call `sh "$SHIPYARD_SCRIPTS/stage_product.sh"`. It refuses a stage with
nothing in it; a product whose every file lives where the OS dictates still gets a tree, holding just
its manifest. It writes the manifest and both
scripts:

- **preinstall**: first, for every `--requires <short>` (repeatable), refuses to proceed — before
  `mavergreen unlink`, before anything else — if `usr/local/mavergreen/<short>/mavergreen.plist` is
  missing on the target volume, naming this product's display name, `<short>`, and its releases URL
  (from the registry) on stderr, and exits 1 having changed nothing. `--requires <short>>=<version>`
  also refuses when that manifest's `version` is older than `<version>`, or is missing or
  unorderable (`1.0-rc1`), naming the minimum and the installed version; every unmet requirement
  is reported before it exits. Then `mavergreen unlink
  <product>` if a helper exists; then the product's
  `--preinstall-hook`, which still sees the outgoing version's tree and bundles; then removes each
  bundle directory (`.app`, `.kext`, `.prefPane`, `.plugin`, `.bundle`, `.framework`, `.jdk`) that the
  installed manifest lists in `outside`, so a file the new version drops (from Sparkle, say) cannot
  linger inside a bundle and break its code-signature seal; then removes
  `/usr/local/mavergreen/<product>` (never `var/`). Listed files are left for the payload to
  overwrite, and an entry the helper's uninstall would refuse (absolute, `.`/`..`, in the tree, a
  symlink, or under a parent that resolves off the volume) is left alone. With no readable manifest,
  no bundle is removed. A bundle or tree it cannot remove is reported, never failing the install:
  files the new version dropped may linger.
- **postinstall**: `mavergreen link <product>`, failing the install if it fails; then, on the boot
  volume only, `mavergreen slim apply <product>`, whose failure prints `<product>: could not slim; the
  universal tree stays` and never fails the install; then the updater's agent load (`--updater-app`,
  whose place and label come from the registry); then the `--postinstall-hook`.

`--requires` replaces a hand-written "is product X installed?" or "is it new enough?" check in a
preinstall hook: 1password once checked for Porthole and Container Tools, signal-desktop only for
Porthole, and Porthole for nothing, and the three drifted. Each `--requires <short>` must name a
different, registered product (`scripts/product-names`); an unregistered or self-naming
`--requires` fails staging (exit 2). A minimum (`--requires container-tools>=20261019.1`) is
compared by `scripts/lib/vercmp.sh`, the family's one comparator, which the preinstall carries
inline; a minimum it cannot order (empty, `1.0-rc1`, `abc`) fails staging (exit 2). It does no
old-layout detection, and is stage_product-only: it never reaches `render-manifest.sh` or the
manifest. `--requires-on-host ARCH:SHORT[>=VERSION]` is the same requirement for one host arch, and
`--slim-host GLOB` names the host payload slim may thin; both are in "The toolchain: one product,
default target 10.9 x86_64".

Require what you use, at the version that has it. The 10.9 SDK is installed once, by
`sudo longboat sdk install 10.9`, as the product `sdk10-9`, and each toolchain's `SDKs` links to
`../sdk10-9/SDKs` instead of shipping a copy. So clang-22's toolchains require `sdk10-9`, with no floor: every
Longboat that installs `sdk10-9` (20261129.1 on) writes its `SDKSettings.json`. The old
`sdk109` and `sdk113` stay installable and uninstallable, and an installed toolchain's `../sdk109/SDKs`
still resolves, until every released toolchain requires `sdk10-9`. A `--requires`
binds every repo whose CI installs that pkg, too: a 10.9 test that installs a toolchain first
installs Longboat's pinned release and runs that command, as clang-22's and swift's
`on-mavericks` jobs do. Pin it as clang-22 does: a `components/longboat/version` labelled CI only
in `INGREDIENTS.md`, released by nothing. Longboat refuses to uninstall `sdk10-9` while a toolchain
links into it.

Both anchor on Installer's target volume and never on `/`: with none, the preinstall removes nothing
and the postinstall fails. **A product's own steps go in the hooks**, appended to the generated
scripts, never in a hand-written script: that is what keeps unlink-remove-link the same in every
product, and check 23 enforces the call. Hooks see the volume as `$ROOT` (empty for the boot
volume), and **a hook touches the running system (`launchctl`, `kextload`, `open`, …) only inside
`if [ -z "$ROOT" ]; then … fi`**: an install to another volume must not load that volume's jobs or
kexts into the system doing the installing. The updater's agent load follows the same rule. **Each
hook runs in a subshell, and its last command's status is its verdict.** `stage_product.sh` refuses
to stage a hook that `sh -n` rejects. A failing preinstall hook stops the install before the tree is
removed, which is how a preset refuses a missing dependency. When a helper is installed, the
outgoing version is relinked; if that relink fails, the preinstall says so and names
`mavergreen link <product>` as the remedy. A failing postinstall hook fails the install, but
Installer does not roll back: the product stays installed and linked, and whatever the hook did
before it failed stays done. So a best-effort step ends `|| true`, and an essential one records its
failure: the hook starts `_rc=0`, the step ends `|| _rc=1`, and the hook ends `[ "$_rc" -eq 0 ]`. A
guard is written as `if [ -z "$ROOT" ]; then …; fi`, never as `[ -z "$ROOT" ] && …` on the last line
(that line is false on another volume). A hook contains no `exit` and no `set -e`: the subshell sits
left of `||`, so `set -e` inside it is silently ignored, not enforced.

### Kexts that load at boot

**A family kext is unsigned, so stock 10.9 loads it only by exception.** Without
`kext-dev-mode=1`, kextd refuses an unsigned kext in `/Library/Extensions` ("invalid signature for
<id>, will not load") unless its bundle id is a key of `OSKextSigExceptionList` in
`/System/Library/Extensions/AppleKextExcludeList.kext/Contents/Info.plist` (Wowfunhappy's mechanism,
proven in Recaulk). kextd reads that list once, so it is restarted after the list changes.

The doctrine: **add exactly the declared bundle ids and nothing else, each at the installed kext's
own `CFBundleVersion`; remove them at uninstall; never touch any other key of Apple's file.** The
facility does all three; no product edits the file itself.

`stage_product.sh --boot-kext <bundle id>` (repeatable) names a kext staged anywhere under the stage;
staging refuses an id no staged kext carries, an id two kexts carry, and a kext whose `Info.plist`
is not XML or whose first `CFBundleVersion` is not its top-level one. Then:

- the product's tree gets `libexec/mavergreen/kext-sig-exception` (shipyard's
  `scripts/kext_sig_exception.sh`, `add PLIST ID VERSION` / `remove PLIST ID`, which changes only that
  `<key>`/`<string>` pair and refuses a binary plist or one with no list) and a generated
  `libexec/mavergreen/pre-uninstall` that removes each id from the target volume's list, so
  uninstall needs no shipyard. A `pre-uninstall` the product staged itself is kept as
  `pre-uninstall.product` and runs first; its failure stops the uninstall, as before.
- the generated postinstall, right after `mavergreen link` and before the updater's agent and the
  `--postinstall-hook`, lists each id at the installed kext's `CFBundleVersion` in the target
  volume's list and, on the boot volume only, runs `launchctl stop com.apple.kextd` (launchd starts
  it again). So a hook that loads the kext's LaunchDaemon runs after kextd has reread the list. A
  failure is reported, naming `kext-dev-mode=1` as the fallback, and never fails the install; a
  volume with no exclude list (not 10.9) is skipped quietly.

Conformance enforces it from the pkg: a kext directly in `Library/Extensions` that loads other than
as a dependency (a library kext declares `OSBundleCompatibleVersion` and no `IOKitPersonalities`)
is listed through `--boot-kext` or declared `- kext-sig-exception:<id>: <reason>`; an id listed for a
kext the pkg does not ship fails; and a pre- or postinstall that names `AppleKextExcludeList` or
`OSKextSigExceptionList` outside the generated block fails, with no deviation.

Revisit if an Apple update on 10.9 replaces or reshapes the exclude list (the tool then refuses and
installs fall back to `kext-dev-mode=1`), or a product needs a broader change to that file than its
own ids.

### Where a product may install

**Everything a pkg installs says it is ours, and lands where the family puts things.** Read from the
payload itself (`artifact-facts.sh` expands each pkg; a filename or a recipe is a claim, the payload
is the fact), twelve checks, each excusable only by a scoped, reasoned deviation:

| Check | Default rule | Deviation scoped to |
|---|---|---|
| `identifier` | the pkg's identifier is `dev.mavergreen.*` | the pkg filename |
| `bundle-id` | every TOP-LEVEL bundle (`.app`, `.prefPane`, `.kext`, `.bundle`, `.framework`, `.jdk`, …; not one nested inside another, so Sparkle.framework inside an updater is not asked) has a `CFBundleIdentifier` under `dev.mavergreen.*` | the identifier |
| `launchd-label` | every `Library/Launch{Agents,Daemons}/*.plist` has a `Label` under `dev.mavergreen.*`, and is named `<Label>.plist` | the Label |
| `install-path` | every installed file or link is under `usr/local/mavergreen/<the product its manifest names>/`, `Applications/` or `Library/Application Support/Mavergreen/`, or is a `dev.mavergreen.*` launchd plist — or is under `usr/local/mavergreen/.base/` in an archive that carries `dev.mavergreen.base` | the installed path (glob; `*` spans `/` and spaces) |
| `manifest` | a pkg that installs anything besides the base's staged helper carries exactly one manifest; its `product` is its directory; its `identifier` is the one the registry gives that product, and one of the pkg's components; its `outside` names everything installed outside the tree, exactly as uninstall would remove it (the entry itself, or a bundle directory and what is inside it), with no entry left unused and none in a shape the helper refuses; every `generated` entry has a shape the helper accepts, and need not be in the payload | the pkg filename |
| `base` | a pkg carrying a manifest lists `dev.mavergreen.base` as its first component | the pkg filename |
| `updater` | a Sparkle updater (a top-level bundle with `SUFeedURL`) is `Library/Application Support/Mavergreen/<short>-updater.app` with bundle id `<pkg identifier>.updater`; a pkg with an updater installs the LaunchAgent `<pkg identifier>-updatecheck`; every launchd Label containing `updatecheck` is that one | the pkg filename |
| `feed` | an updater's `SUFeedURL` is `https://github.com/Mavergreen/<repo>/releases/latest/download/<short>.xml`; the dist carries `<short>.xml` for every updater its pkgs install (a build that does not sign runs `stand-in-feeds.sh`, which stages an unsigned stand-in); a manifest's `appcast` is that feed when the pkg ships an updater and empty when not; a feed describing a product's pkg is named `<short>.xml` | the pkg filename, or the feed's filename |
| `line` | a product of a line repo (one whose registered repo ends in `-<number>`) declares a line; a lined product's line, minus a `-cross` suffix (which goes when `scripts/retiring-cross-names` is empty, at the last pair family's merge), is its repo's suffix (`golang-126`) and its version's first one or two components without the dot (`1.26.8` → `126`, `22.1.1` → `22`) | the pkg filename |
| `repository` | with `$GITHUB_REPOSITORY` set, every product a release ships is registered to that repo (by name; the owner is not compared) | the pkg filename |
| `requires-on-host` | every manifest `requires-on-host` entry names `x86_64` or `arm64`, and a product the registry names that is not the manifest's own (see "The toolchain: one product, default target 10.9 x86_64") | the pkg filename |
| `slim-host` | a product with fat Mach-O under `bin/` or `libexec/` declares `slim-host` globs (see "The toolchain: one product, default target 10.9 x86_64") | the pkg filename |

Paths are relative to `/`, after each component's `install-location`; a manifest is read only from a
component installed at `/`, since a product tree always is.

**Why a default, and why deviations stay legal.** An identifier or path that isn't ours collides with
someone else's: tailscale once installed its daemon as `com.tailscale.tailscaled`, the Label upstream's
own `tailscaled install-system-daemon` writes, so the two installs could silently overwrite each other.
But some products genuinely must go elsewhere, only where the OS dictates, and those say so: a kext
loads only from `/Library/Extensions`, a prefpane only from `/Library/PreferencePanes`, a
BezelServices plugin only from where BezelServices looks. (swift-runtime once kept `/usr/lib/swift` on
this ground; since 6.4.0-mavericks.2 programs find it through an rpath into its tree,
`/usr/local/mavergreen/swift-runtime/lib/swift`, so it needs no exception.) Each such file is still in `outside`,
because rendering lists it, so uninstall removes it; and even a product whose every file lives where
the OS dictates still stages a tree, since its manifest is how uninstall finds them. Sparkle updaters
stay in `Library/Application Support/Mavergreen/` until Mavericks Lineup retires them.

```markdown
## Conformance deviations

- install-path:Library/Extensions/*: 10.9 loads third-party kexts only from here
- bundle-id:as.acidanthera.*: upstream's kext, shipped unmodified under upstream's identity
```

**No upgrade migrations while the family has no users.** The 2026-09-22 flag day moved every
identifier from `dev.modernmavericks.*` to `dev.mavergreen.*` without shipping code to retire the old
names from existing installs, because there were none to protect: a maintainer's own box is cleaned by
hand. The move into `/usr/local/mavergreen` was the same: pkg identifiers did not change, so
installing a moved product over its old version leaves the old files where they were, and the
maintainer removes them by hand, once. A pkg's pre/postinstall handles upgrades from its own current
identity and layout only. The day the family has real users, a rename or a move needs a retirement
plan, written with its exit condition (see "A "transitional" decision without an exit task is a
permanent one", below).

## A "transitional" decision without an exit task is a permanent one

When a review accepts something as transitional — "for now", "until X is
factored out", "a defensible first step" — **that acceptance must create a
task, with the exit condition written down.** Otherwise the transitional state
becomes the permanent state, silently, and the reasoning that justified it is
buried in a review nobody re-reads.

The case that produced this rule: macho-tools' `macho9` CLI was specified as
"one library, one multi-call CLI". Its plan told the implementer each verb
should be "delegating to existing code" — wording that permits calling a
library function OR running an existing binary. The implementer chose to
`fork`/`exec` the sibling `change_dylib` binary for four verbs, because the
ordinal-renumbering logic was not yet factored out and that file was outside
the task's scope. The controller caught it and made it the review's central
question. The reviewer approved it, with genuinely good reasons: no shell so no
injection surface, refusal fidelity preserved through `WEXITSTATUS`, and it
avoided re-implementing renumbering that had twice shipped loader-crashing
bugs.

Every step of that was correct. The result was still wrong: two plans later,
`macho9` was still a delegator, and a follow-up plan to replace those tools
with wrappers onto `macho9` turned out to describe a **cycle** — the wrapper
would call `macho9`, which would call the binary the wrapper replaced. Nobody
had written down when the transition ends, so it did not.

- **Name the exit condition when you accept the compromise**, not later:
  "delegate by subprocess until `ordinals` is extracted; then convert" is a
  task. "Defensible for now" is not.
- **Put it in the plan, not only in the review.** Reviews are read once;
  plans are executed.
- **A later plan that assumes the transitional thing is finished is the
  failure mode.** The follow-up plan here was written against what the CLI was
  *specified* to be rather than what it *was* — and only a whole-branch review
  reading the actual code caught it.
- Corollary for spec wording: prefer "call the library function" over
  "delegate to existing code". Ambiguity in a plan is executed, not queried.

## Comments cite a reason, or they don't exist

**Default: no comment.** Prefer making the code say it instead — a named function, a named variable, a
test whose FAIL message is the sentence you were about to write in a comment. A comment is the one
artifact in a repo that can be confidently wrong while every test stays green: code that's wrong fails
something, a comment that's wrong misleads the next reader indefinitely and no gate ever looks at it.

**The test that decides: only things that can't be expressed as tests.** Two shapes an author reaches
for a comment to justify, and the conversion for each:

- *"This looks redundant, but it's load-bearing"* → write the mutation-verified test that fails when the
  line is deleted, then delete the comment. **Mutation-verify it, don't just read it**: break the
  behaviour the comment was protecting and confirm the test actually goes red. This is not optional —
  three tests in this convention's own rollout could not fail as first written, and every one was found
  by breaking the behaviour, not by re-reading the test.
- *A wire-format or compatibility warning* ("this must stay in sync with…", "a stale value here reads as
  valid") → write the golden test that pins the format, then delete the comment.

**A conversion moves the knowledge, it does not drop it.** The *why* goes into the new test's FAIL
message, so it's still there the moment someone needs it — a test that fails with only "assertion
failed" has thrown the comment's content away as surely as deleting it would have.

**When a comment survives that question, it cites one of two reasons — the set is closed, and only
Amitai extends it:**

- **`# platform:`** — an external fact about the platform or a tool, and only that: BSD `mktemp` needs a
  template, `lipo -archs` is absent on 10.9, Rosetta's `uname -m` lies, `gh release list --json` has no
  `body` field. Free prose on the tag line. The *decision* such a fact justifies is not this comment —
  it belongs in a `fail()`/FAIL message, its own separately-cited `# spec:`, or nowhere. Packing "…and
  that's why we do X" onto the same line is exactly how a closed set drifts into a catch-all.
- **`# spec:`** — a pointer to where a decision lives, and the **tag line itself must carry a locatable
  citation**: a path, a filename with a known extension, a `YYYY-MM-DD` date, or a numbered
  decision/check/ruling (`check 14`, `decision 3`). Continuation lines, indented under the tag, stay
  free prose — only the first line is checked. This is enforced, not aspirational: a review found 111 of
  202 `# spec:` tags under `tests/` were the original untagged comment with a four-character prefix
  bolted on — the closed set drifting into the catch-all it exists to prevent — and the tag-line rule
  closed it (2026-09-13).

An unrecognised tag fails the gate, and the failure says so directly: **propose a new reason to Amitai,
do not invent a tag.**

**No budget, no density target.** There is no per-file cap, no ratio, no repo-wide ceiling. A cap
rewards cramming several facts onto one line, and it makes deleting a *needed* comment the cheapest way
to pass a count. Rarity is supposed to come from the friction of citing a real reason, plus review — not
from a number.

**Exempt, structurally: shebangs, machine directives, `# usage:` blocks, and heredoc bodies** — `#!`,
`# shellcheck …`, a `# usage:` block, and the payload of a heredoc (`package-pkg.sh` writes a whole
script inside one; a shell can't open a heredoc from inside a comment, so the scanner doesn't read one
as commentary either). **These are limitations, not sanctioned homes for prose that would fail as a
whole-line comment.** An inline trailing comment (`cmd # because…`) sits outside the gate for the same
reason: finding a `#` reliably inside a shell line needs a parser, not a regex, and that gap is tolerated
rather than offered as a place to move rationale that couldn't earn its own `# platform:`/`# spec:`
line. `# usage:` blocks are exempt because they carry the *contract* a reader needs before running a
script — what to pass, what comes back — not because they're a home for design rationale; a few have
absorbed some anyway, and nothing mechanical catches it. Say it plainly: this is the one exemption
nobody can police.

**The gate checks that a reason is cited, never that it's true.** All three false claims that prompted
this convention — a parser claim, a conformance-checker claim, a stale-marker claim, each wrong and each
sounding authoritative — would have passed a citation check outright. Truth still costs a reviewer; this
convention buys back volume, not correctness.

**Enforced by `scripts/check-comments.sh`, run as check 15 below.** Optional paths, defaulting to every
tracked `*.sh` and `*.yml`; exits 0 clean, 1 on any untagged or unrecognised comment, 2 on a usage error
(a path named on the command line that isn't a readable file — a typo'd glob must not read as "clean").
**It is opt-in, by a repo-local `comment-reasons` file** (one recognised tag per line: `platform`,
`spec`). `check-family-conventions.sh` runs in all fourteen consumer repos through the moving `@v1` tag,
so a check that fired the day it landed would redden every consumer at once — a repo adopts by sweeping
its own tree and committing its own `comment-reasons`; until then check 15 exits 0 in that repo,
silently. A repo that wants one declared exception states it under `INGREDIENTS.md`'s `## Conformance
deviations`, in the same `- comments: <reason>` line shape `check-artifact-conformance.sh` already
reads — but not its grammar: that checker's `<check>:<glob>` scoping is rejected here, not honoured, so
the deviation is repo-wide, takes no glob, and a scoped form (`- comments:vendor/* …`) fails the gate
rather than narrowing it.

## Where superpowers working files go

Specs go in `.superpowers/specs/`, plans in `.superpowers/plans/`, subagent-driven-development ledgers
in `.superpowers/sdd/` (its default), and a repo's backlog in `.superpowers/QUEUE.md`. All of
`.superpowers/` is gitignored and never committed. This overrides the superpowers skills' defaults of
`docs/superpowers/specs/` and `docs/superpowers/plans/`, which those skills honour as a user preference.

**Work items go in `.superpowers/QUEUE.md`, never in GitHub issues.** "Queue it", "add it to the
backlog", "note that for later" all mean a new entry there, with its evidence. Issues are for the
product's users to file; an agent opens an issue or a pull request only with the maintainer's express
permission for that one. The plugin's PreToolUse hook (`hooks/work-items-go-in-the-queue.sh`) asks the
maintainer before any `gh issue create`, `gh pr create` or MCP create_issue/create_pull_request on a
Mavergreen repo. A `grep` for an existing backlog skips the gitignored `.superpowers/`, so read
`.superpowers/QUEUE.md` by name (container-tools filed two issues on 2026-10-18 after such a grep).

They are ephemeral: a plan describes a transition, not a system, and is wrong about the system it
produced once the transition lands. So no tracked file cites one of them, or a plan task, review
finding or round: write the reason in, where a reader without the file can use it. `.idea/` (an IDE's
per-user state) is likewise ignored and never tracked. Check 27 below enforces both, and fails a tracked
backlog by any of its usual names, and a tracked line citing a queue entry by number.

## Before you plan or execute: open issues and pull requests

In a repo that has been pushed to GitHub, when a session starts, and again before planning or
executing superpowers work in it, list its open issues (except Renovate's Dependency Dashboard) and its
open pull requests, Renovate's included:

```sh
gh issue list -R Mavergreen/<repo> --state open   # ignore "Dependency Dashboard"
gh pr list -R Mavergreen/<repo> --state open
```

Renovate pull requests should merge themselves; one that stays open is a symptom, not a backlog. For
each item, tell the maintainer before starting the work:

- **A person is waiting** (an issue or PR from someone, or a question in one): suggest a reply for the
  maintainer to send. Never post it yourself.
- **A Renovate PR is not going to clear itself** (a failing required check, a merge conflict, a pins-bot
  step that cannot run, an update that needs a code change): say why, and suggest what to do about it.
- **Anything else open**: say what it is and whether it bears on the planned work.

## Family conventions (checked, not just written down)

`sh "$SHIPYARD_SCRIPTS/check-family-conventions.sh"` runs in every product repo's CI and **fails the build**
on any of these. It exists because seven repos started from one shape and drifted into two publishers,
four concurrency policies, three repos not running their own tests, and 11 copies of one incantation —
none of which anything detected. A convention that is not checked is a convention that drifts.

**"On a non-comment line" matters, and it is checked for, not assumed:** every presence question below
goes through a shared `ci_mentions()`/`strip_arg()` helper that drops whole-line comments first (a
trailing inline comment on a line that also carries code still counts — dropping the whole line would
also drop a real `--out`). Unfiltered, this family's own habit of documenting a rule right in the
workflow it governs makes it wrong in both directions: an appended `# never: cp
release-notes/README.md dist/RELEASE_NOTES.md` turned a correct openssh red, and magic-trackpad2's five
comment-only mentions of `release-notes.sh` kept the gate printing "ok" after its one real invocation
was replaced by `:`. A gate a maintainer reddens by writing the rule down is the check-7d failure of
2026-09-09 again, and `@v1` carries either direction to twelve other repos within minutes.

**This table is the checks' authority, not the script's comments.** `check-family-conventions.sh` used
to label each check with its own numbered `# 1.`, `# 2.` header; the comments sweep (2026-09-13) removed
them along with every other unreasoned comment in the file. A check is now identified by its `fail()`
message and, where it needs to cite an authority, a `# spec: SKILL.md "Family conventions" check N`
pointing back into the row below — so this table, not the script, is where a check number is defined.

Checks ported to `mavergreen-fleet check` leave this table: the rule's message states the rule and
the fix, and `mavergreen-fleet check --rule NAME` runs one. Ported so far: 8 (`workflow-parses`), 40d (`no-tag-trigger`), 1 and 1b (`release-concurrency`), 36 (`macos-runner-declared`), 38 (`macos-needs-linux-first`), 39 (in `macos-job-gated`), 40b (`version-derived`), 40c (`version-check-job`).

| Check | Why it is a gate |
|---|---|
| **2.** Test files exist ⇒ some workflow runs them, on a non-comment line | Nine unrun tests, two silently rotted, is what "we'll wire it up later" looks like — a commented-out `run-repo-tests.sh` line must not read as wired |
| **3.** `INGREDIENTS.md` exists | An input nobody documented is an input nobody is watching |
| **4.** No Renovate key the shared preset already sets | A local copy silently stops tracking the preset when the preset changes |
| **5. (weak form)** some workflow mentions `publish-release.yml`, `--notes-file`, `body_path` or `--generate-notes`, on a non-comment line | Only asks whether *some* notes reached the release — an empty body ships unnoticed, as tailscale's did on every release. Kept for a repo that has not adopted `publish-release.yml`; superseded for wiring by check 14 below, which a `--generate-notes` repo now fails outright |
| **7.** `VERSION` is **not committed** (an untracked one is fine — it's a build product) | The committed copy drifts: container-tools built `-mavericks.14` from a file saying `.2`, which also made its tag path (`tag == VERSION`) impossible to satisfy |
| **9.** No `INGREDIENTS.md` row marked ❌ unless it says **untrackable** | An ingredient nobody tracks goes stale silently; a bare ❌ reads as an oversight rather than a decision |
| **11.** A **committed** `build/` or `scripts/upstream-release-notes-url.sh`, or an `INGREDIENTS.md` line `No upstream release notes: <reason>` | A `-mavericks.1` exists to ship someone else's changes; notes that name the version without linking what changed leave the reader to go find it |
| **12.** A workflow that runs `sign_and_appcast.sh` has some workflow calling `scan-for-key.yml`, on a non-comment line; and every call to `sign_and_appcast.sh` passes `--product` and `--feed-dir` and redirects nothing (`>`, other than `2>`), read as one command across lines that end in `\` | A signing run's logs are public and GitHub masks only the literal secret; `publish-release.yml` refuses a signed release with no scan record, and this catches the missing job on a PR instead — a commented-out mention no longer vouches for the job existing. `sign_and_appcast.sh` writes `<feed-dir>/<product>.xml` itself, so the retired `--pkg … > dist/appcast.xml` call fails here on a PR rather than at signing time |
| **7b.** No `lines/` directory exists at the repo root | `lines/<id>/` is the RETIRED per-line shape (see "Multiple upstream lines" above) — one repo per upstream line now. A reappearing `lines/` means the retired shape crept back |
| **13.** A Renovate manager whose captured pin ends in `-mavericks.N` has a `regex:` versioning that captures N | Default versioning coerces `-mavericks.N` away, so every repackage compares equal and the pin never moves — silently, with the dep listed as tracked. swift-runtime missed three swift-toolchain releases this way |
| **14.** Some workflow calls `release-notes.sh` (not just names it) to build the body, on a non-comment line; the body is never hand-written into `RELEASE_NOTES.md`; no workflow passes `--generate-notes` | This is the check that replaced five hand-rolled shapes: six products published "Automated release for Mac OS X 10.9 (Mavericks)." as their entire notes — every release, including Renovate repackages whose only reason to exist was an ingredient bump — and tailscale published an empty body. Check 5 above only asks whether *some* notes reached the release; this asks whether they came from the one shared generator, checked on the PR, where a human can still fix it cheaply. The publisher (`check-release-notes.sh`, below) checks the body's SHAPE at release time — this checks the WIRING before that |
| **4b.** A `packageRules` entry touching `automerge` carries a `description` saying why | The family default is ship-if-green. An exception is legitimate only where a bad bump would BUILD FINE AND BE WRONG (swift-toolchain: a minor Swift bump needs `LLVM_BRANCH` to follow, which no regex can infer). Unexplained, an exception is indistinguishable from drift |
| **7c.** `build/version.sh` is **not** git-ignored, where the repo uses the wrappers | The version wrappers live in COMMITTED `build/*.sh`. A too-broad ignore (`build/`, `build*/`) makes `git add` skip them without a word: everything works locally and only CI's fresh checkout fails, far from the cause. Ignore build OUTPUT dirs (`/_build/`, `build-*/`, `build/work/`) — never `build/` itself |
| **7d.** Every build output dir the repo writes IS ignored | The mirror of the above. tailscale configured its updater with `cmake -S updater -B build/updater`, a path the shared presets never name, so nothing connected it to `.gitignore`: 7.4MB of CMake output sat untracked AND unignored, one `git add -A` from being committed, its stale `CMakeCache.txt` still resolving a package renamed away months earlier. The family will not agree on one spelling and does not need to — the gate asks the REPO where it writes (every `cmake … -B <dir>` in its workflows and committed shell, plus every `binaryDir` in a committed `CMakePresets.json`) |
| **21.** A repo that builds a `.pkg` (a tracked `pkgbuild`/`productbuild` call outside `tests/` and `test/`, a non-comment `stevedore component` or `stevedore product`, an invocation of `build_component_pkg.sh` or `set_install_floor.sh` (`sh …`, or the path at command position; an echo or comment is not one), or a workflow that runs `sign_and_appcast.sh`; a stevedore-only path can be grandfathered, below) runs `check-artifact-conformance.sh` in some workflow, on a non-comment line — or declares `- artifact-conformance: <reason>`. Checks 21, 24 and 29 judge the repo that publishes the pkg: a build-chain library whose release is a tarball (golang-port) declares `- pkg-builder-library: <reason>`, and the gate refuses that once any workflow names a `.pkg`, runs `sign_and_appcast.sh`, or runs a pkg-building file directly or through scripts that name one, since what a release uploads is filled by scripts and cannot be read statically | The identity and install-path rules ("Install layout and identity") live in the conformance checker, so a product that never calls it is exempt from all of them by omission — four products were, when those rules landed. Exempt-by-default is the opposite of a convention |
| **10.** No shell construct the 10.9 base system lacks, and no `( … )` subshell whose status nothing reads, in tracked scripts and in the guest steps' `run:`/`prepare:` text (`check-shell-portability.sh`; see "A subshell's failure must be read") | These are invisible to CI by construction: they work on the runner and fail on the platform every repo here targets, so the machine that would catch them is the one machine CI never uses. shipyard shipped two (`sort -V`, a bare `mktemp -d`) and reached all seven repos through `@v1` before anyone noticed — one of them turning release notes silently empty rather than erroring |
| **15.** Every comment cites `# platform:` or `# spec:`, delegated to `check-comments.sh`; **opt-in**, only in a repo with its own `comment-reasons` file | See "Comments cite a reason", above, for the full rule. Three false claims that reached review — each confidently wrong, each living in a comment rather than in code — are the reason this check exists at all: a comment is the one artifact that stays wrong while every test passes. Opt-in so `@v1` reaching all fourteen consumers doesn't redden a repo that hasn't swept yet; a swept repo states one declared exception under `INGREDIENTS.md`'s `## Conformance deviations` (`- comments: <reason>`) |
| **16.** Nothing tracked reads the CMake **user package registry** (`~/.cmake/packages`) | the `shipyard-cmake` launcher supplies shipyard's prefix and nothing writes that registry any more, so a script reading it reads a file that is no longer there — and reads it *silently*, resolving to an empty path rather than failing |
| **17.** A repo's **committed** `build/msc.sh` (or `./msc.sh`) equals `$SHIPYARD_SCRIPTS/templates/msc.sh` **byte for byte** | It is the one piece each product carries in order to find shipyard. Eleven hand-kept copies had drifted into three variants, so "the incantation" meant three different things depending on which repo you opened. Tracked copies only — an untracked scratch copy in your worktree is not what the repo ships, and the failure shows the first differing line |
| **18.** No plain `cmake` / `ctest` / `cpack` at command position — in workflow `run:` bodies or in committed `*.sh` outside `tests/` | `MavericksShipyardConfig.cmake` refuses foreign or too-old cmakes on macOS; this finds the call in the PR instead of in the release. `tests/` is excluded because fixtures quote the command on purpose |
| **22.** Every tracked script declares its host in its header — `# platform: host-agnostic` or `# platform: macOS-only -- <why>` — and a host-agnostic one runs no macOS-only tool at command position (`check-host-tools.sh`); **opt-in**, in a repo where at least one script declares | Nothing stopped a script that a Linux job depends on from growing an `otool` or `sw_vers`: it passed every gate and broke on the runner. `check-shell-portability.sh` cannot see it — flawless POSIX sh can still call `lipo`. An undeclared script **fails** rather than defaulting to host-agnostic, because a default makes the gate silently incomplete. Opt-in, like 15, so `@v1` reaching fourteen consumers reddens none of them |
| **23.** A repo that builds a `.pkg` (the same test as 21) calls `stage_product.sh`, on a non-comment line of a tracked, non-test `*.sh`, `*.yml`, `*.yaml`, `*.cmake` or `CMakeLists.txt`, at command position — line start, after `;` `&` `\|` or a backtick, after `$(`, `then`, `do` or `exec`, after a YAML `run:` or a CMake `COMMAND`, any of these optionally followed by `if`, `elif`, `while`, `until` or `!` — spelled `sh` or `/bin/sh` (with any option flags, `sh -e`) and a word ending `stage_product.sh`, or a word ending `/stage_product.sh` (`"$SHIPYARD_SCRIPTS"/stage_product.sh`, `./stage_product.sh`); or declares `- product-layout: <reason>`. A line whose pkg is built by a pinned build-chain library's own script (golang-127 runs golang-port's `build/package.sh`) declares `- staged-by:<library>: <reason>` instead, which the gate honours only while `components/<library>/version` is tracked and non-empty, and which excuses check 23 alone, never 24; revisit when a second library-staged line appears whose library is not a family repo with a release tarball — then teach check 23 to read the pinned library's tarball instead | Conformance enforces the install layout, and `stage_product.sh` is what produces it: the manifest, and the unlink–remove–link install scripts that make an upgrade replace the tree while keeping the selection. A hand-rolled pkg fails `manifest` only at package time; this finds it on the PR. A mention is not a call — `echo "sh stage_product.sh"` does not count, and neither does an assignment (`SP="$S/stage_product.sh"`: a word holding `=`). **Known false negatives:** a bare `stage_product.sh` found on `PATH`; `bash` or `.` instead of `sh`; a call behind a prefix command (`sudo`, `env`, `time`, `command`) or opening a `{ … }` group or a `( … )` subshell; a path with a space or `=` in it (`"$(dirname "$0")"/stage_product.sh`); and a call followed directly by `;` or `)` (`then sh "$S/stage_product.sh"; fi`, `$(sh …/stage_product.sh)`) — give the call its own line, or at least a space before the separator |
| **24.** A repo that builds a `.pkg` (the same test as 21), where `$GITHUB_REPOSITORY` is set, is the repo of at least one short name in shipyard's `scripts/product-names` (by name, not owner); a `product-layout` deviation exempts it | Every feed URL and updater identity is derived from the registry's repo, so a repo the registry does not name publishes feeds no installed updater polls. The short names themselves are known only at package time, where conformance's `repository` check holds each to its registered repo; this finds an unregistered or renamed repo on the PR |
| **25.** A tracked `*.sh`, `*.yml`, `*.yaml`, `*.cmake`, `CMakeLists.txt` or `*.bats` file, `tests/` included, whose content — outside a whole comment line or a trailing ` #…` remark — contains `arch -x86_64`, `arch -arch x86_64`, `/usr/bin/arch -x86_64` or `softwareupdate --install-rosetta`, carries a matching `rosetta:<path>` deviation | The family is retiring Rosetta (see "Rosetta", above) — an undeclared use is invisible until someone has to sweep every repo by hand the day macOS 28 ships. There is no exemption for `tests/`: a test that still runs the shipped x86_64 product under Rosetta runs translated, so it needs a declaration until it moves to the acceptance job. This is a text match, not a command-position check like 23's: a quoted MENTION on an otherwise-unrelated line (`echo "… arch -x86_64 …"`) still counts, because excluding quotes reliably is not practical in BWK awk/sed. **Known limits:** `arch -e VAR=… -x86_64` (something between `arch` and its flag) and `arch "-x86_64"` (the flag itself quoted) are both invisible, since the match needs the literal flag text directly after `arch`; so is a build that runs an x86_64 binary it built earlier some other way (an Apple Silicon build whose `make` just executes x86_64 host tools it compiled). Both still need a declaration and rely on it alone, not on being caught |
| **26.** No tracked Renovate config other than `.github/renovate.json` (`renovate.json`, `renovate.json5`, `.renovaterc`, `.renovaterc.json`, `.renovaterc.json5`, `.github/renovate.json5`, `.gitlab/renovate.json`, `.gitlab/renovate.json5`), alone **or** beside it; a path is excused by `- renovate-path:<path>: <reason>` | Checks 4, 4b and 13 read only `.github/renovate.json`, and shipyard's configure step scaffolds it when absent, so a config kept elsewhere exempts its repo from them without anyone deciding it should, and beside the scaffold is dead config (Renovate takes one by precedence). Fix: `git mv <path> .github/renovate.json` |
| **27.** `.gitignore` has a line ignoring `.superpowers/` and one ignoring `.idea/` (`.superpowers/`, `/.superpowers/`, `.superpowers` or `/.superpowers`, likewise for `.idea`), no file is tracked under `.superpowers/`, `docs/superpowers/` or `.idea/`, and no backlog is tracked anywhere (a file named `BACKLOG`, `QUEUE` or `TODO`, any case, bare or `.md`, `.markdown` or `.txt`), and no tracked line cites a queue entry by number (`QUEUE #n`, `BACKLOG #n`, also when a line break splits the name from the number) | Superpowers specs, plans, ledgers and backlogs are ephemeral: a plan describes a transition, not a system, and once the transition lands the plan is wrong about the system it produced. Committed, it reads as documentation and misleads the next reader (and `docs/superpowers/` is not a place the family uses at all). An IDE's per-user state is the user's, not the project's: committed, it churns on every checkout and fights each contributor's own settings. Both belong in the working tree and out of history, and an ignore line alone is not enough, since it does nothing for a file already tracked, so the check asks git as well. A backlog is the same kind of file under another name: two repos kept theirs as a tracked `BACKLOG.md`, and a code comment cited an entry by number. A citation resolves only in the checkout that has the queue, so a reader elsewhere gets a number and no reason |
| **28.** Nothing a build or test fetches is taken as whatever is newest: no tagless `gh release download`, no `gh release view` of another repo without a tag, no fetch command (`curl`, `wget`, `shipyard_curl`) or `gh api` on a `/releases/latest` URL, no `@latest` install (`npm install`, `npx`, `go install`, `pipx`, `cargo install`, `uvx`), no `:latest` image (`FROM`, `image:`, `docker pull/run`) — in `*.sh`, `*.yml`, `*.yaml`, `*.cmake`, `CMakeLists.txt`, `*.bats` and Dockerfiles, tests included, comments excepted — unless INGREDIENTS.md's `## Conformance deviations` declares `- unpinned:<path>: <why it must be the newest, and when to reconsider>` | A pin in a file a Renovate manager tracks makes every change a commit with CI attached; "latest" lets someone else's release change this repo's results with no commit to blame. It drifted exactly that way: python-315's CI installed longboat's latest, shipyard's on-target job python-315's latest, and `sign_and_appcast.sh` signed every family release with the latest `ed25519` pkg, unverified (all 2026-10-18). A feed URL, an install hint or an end-user `install.sh` names a newest-release URL without fetching it at build time, so only a fetch command's line counts |
| **29.** A repo that builds a `.pkg` (the same test as 21) has a job in `release.yml` whose steps use `Mavergreen/mavericks-vm@`, or that calls a local reusable workflow (`./.github/workflows/<file>.yml`) whose steps do (comments do not count; an uncalled job in another workflow file and a remote reusable workflow do not count), and the job calling `publish-release.yml` (else the job named `publish`) lists one such job in `needs:`, as a list or a scalar; or `INGREDIENTS.md` declares a bare `- on-target: <reason>`. A scoped `- on-target:<part>: <reason>` declares a coverage gap and exempts nothing; a glob for `<part>` is refused | A pkg nobody installed on 10.9 is the one failure every modern-host gate misses by construction: the runner that would catch a missing symbol, a postinstall that assumes a newer tool or a stale install is never 10.9. Two failures: no such job, and a publish that does not need it, since a job publish does not wait for is a report, not a gate. See "Acceptance on real 10.9", above |
| **35.** No tracked `*.sh`, `*.yml`, `*.yaml`, `*.cmake` or `CMakeLists.txt` outside `tests/` and `test/` calls the system `pkgbuild` or `productbuild` on a non-comment line, unless the path is grandfathered or INGREDIENTS.md declares `- packager:<path>: <reason, exit>` | The pkg is built by stevedore, which runs on any host; a direct call keeps the build on a scarce macOS runner. This steers repos off the system packager one path at a time, and `@v1` moving reddens none of them while their lines stand |
| **37.** `release.yml` has a job named `modern-smoke`, whose `runs-on` names a `macos-*` runner and which the publish job (the one calling `publish-release.yml`, else `publish`) lists in `needs:`, exactly when INGREDIENTS.md declares an `- arm64:<glob>: <reason>` deviation; a declaration with no such job and a job with no declaration fail with different messages. An `- arm64-pure-go:<glob>: <reason>` declaration needs no job, and a job beside only such declarations fails with a third; conformance proves each slice one covers instead ("Pure-Go arm64 slices are proven on Linux"). At package time, `check-artifact-conformance.sh` fails every pkg Mach-O with an `arm64` or `arm64e` slice whose install path no `arm64:<glob>` or `arm64-pure-go:<glob>` matches, except inside a Sparkle updater bundle (the registry's derived updater app, where the product has one). A bare `- arm64: <reason>` or `- arm64-pure-go: <reason>`, or a glob of only `*`, `?` and `/`, is refused by `deviations.sh`. A repo grandfathered as `modern-smoke` skips the job check, and conformance reports its undeclared slices as `::warning::` instead | An arm64 slice is a deviation ("x86_64 by default; arm64 only with a reason", above), and one shipped untested runs first on a developer's Apple Silicon Mac. The job is that slice's on-target acceptance, as check 29's is the x86_64 slice's on 10.9. The modern-smoke job also needs its own `macos-runner` declaration (fleet's `macos-runner-declared`), a Linux job in its `needs:` (fleet's `macos-needs-linux-first`) and the publish job's `if:` (fleet's `macos-job-gated`) |
| **40.** INGREDIENTS.md has a `## Versioning` section: one `- <scheme>` line (or `- <short>: <scheme>` per product) whose scheme is `port`, `self-upstream-date`, `semver`, `date-semver` or `counter`, read by `versioning.sh`; an unknown scheme, a malformed entry or no section fails. No deviation or grandfathered line excuses it | Which scheme a product follows was implied by the script its workflow happened to call, so nothing could say a release broke it: container-tools shipped own-code changes as `20261025.17` and `.19`. A declaration is what the gates compare a version against. See "Versioning", above |
| **41.** No tracked `*.sh`, `*.yml`, `*.yaml`, `*.cmake`, `CMakeLists.txt`, `*.bats` or `CMakePresets.json` outside `tests/` and `test/` names, outside a whole comment line or a trailing ` #…` remark, `mavericks_require_expected_mode`, `MAVERICKS_EXPECTED_MODE`, the preset `mavericks-native` or `mavericks-cross`, or compares `MAVERICKS_MODE` or `mavericks_mode` (the variable, the function or `mavericks_mode.sh`) with `native` or `cross` on the same line (`= cross`, `!= cross`, `STREQUAL "cross"`, a quoted `"native"`, a `native|cross` case list), unless the path is grandfathered or INGREDIENTS.md declares `- toolchain-names:<path>: <reason, exit>`. Each message names the replacement: delete the call or the variable; `mavericks-x86_64` or `macos-arm64`; the values `mavericks` and `modern`. **Known false negatives:** a mode copied into another variable first, and a `case` whose patterns sit on later lines. Revisit (and retire the check) when no family repo has needed it for one release cycle after the unified-toolchains wave | The unified toolchains (2026-11-25) removed these names, and `@v1` carries the removal to every consumer at once. A removed preset or function fails loudly, but a comparison against an old mode value is simply false everywhere, so a repo builds the wrong way and can ship it. This turns that silent break into a named one, with the fix. It refuses; it is not a shim |

**Grandfathered findings.** `scripts/conventions-grandfathered` holds one `<check> <repo> <job|path>` line per
finding that predates checks 21 (widened), 35, 36, 37, 38 and 41, conformance's `cxxabi` and `no-standalone`, and check 10's unchecked subshell, under the check names `artifact-conformance`,
`packager`, `macos-runner`, `modern-smoke`, `linux-gate`, `toolchain-names`, `cxxabi`, `standalone` and `unchecked-subshell`; a line, like a declared deviation, excuses its finding. An
`unchecked-subshell` line is keyed per tracked path (`unchecked-subshell <repo> <path>`): that path's findings warn, and a new path fails, but a path already listed may gain one unnoticed. A
`cxxabi` line is keyed per installed path (`cxxabi <repo> <path>`, spaces as `%20`), so a new path with a
second runtime in a grandfathered repo still fails. A `standalone` line is keyed per product
(`standalone <repo> <short>`, the short registered to that repo; see "Standalone archive"), and
conformance reads its repo from the registry, so it warns in a local run too. A
`modern-smoke` line is keyed per repo (`modern-smoke <repo> release.yml:modern-smoke`): it skips check 37's
job check, and conformance warns about that repo's undeclared arm64 slices instead of failing them.
Conformance knows the repo only from `$GITHUB_REPOSITORY`, so a local conformance run without it fails a
grandfathered repo's slices and paths rather than warning. A repo is its
`$GITHUB_REPOSITORY`, else the name in `origin`'s URL (https or ssh), so a local run agrees with CI. It exists so moving `@v1` turns no repo red without a push per repo; converting a
runner or a packager call deletes that repo's line. `tests/check-family-conventions-7-test.sh` asserts it
is sorted, free of duplicates and well-formed (the repo set is every org repo whose workflows call `family-conventions.yml`, registered or not), and pins each check's line count as a
ceiling that may only go down. Regenerate with `sh scripts/gen-conventions-grandfathered.sh <clones-dir> > scripts/conventions-grandfathered`
(an empty or new `<clones-dir>`, which it marks and owns; it lists the org's repos with `gh`, clones or refreshes each, keeps those calling `family-conventions.yml`, runs the gate
without the file in each). For `modern-smoke`, `cxxabi` and `standalone` it also downloads each repo's latest release's pkgs and standalone archives into
`<clones-dir>/.releases/` and runs `artifact-facts.sh` and conformance on them, since a repo that ships an
undeclared arm64 slice and has no `modern-smoke` job passes the gate, and `cxxabi` is found only in what
shipped (each undeclared path with a `cxxabi-*` fact), as is `standalone` (each product conformance
finds with no archive); that needs `lipo`, `otool` and `nm`
(or `LIPO`, `OTOOL` and `NM`), and a release it cannot read fails the run. A new check that needs the
treatment adds its name to that script, the test and this paragraph.

**The required gate (checks 30-34, not landed yet; adopted per repo).** Branch protection requires one check
per PR-triggered workflow, `required (<stem>)`, so a job added later is covered without touching the
protection. Each such workflow ends in this job, which lists every other job in its `needs:`:

```yaml
  required:
    name: required (<stem>)
    if: always()
    needs: [every other job]
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/shipyard/.github/actions/required-gate@v1
        with: { needs: "${{ toJSON(needs) }}" }
```

It fails when a needed job failed or was cancelled; skipped passes. `needs` is the action's only input,
and an empty one is a misconfiguration (exit 2). `required-checks.sh [DIR]` prints what a repo's
protection must require, read from its workflows, and `setup-family-repo.sh settle` uses it. A
release workflow's `publish` job gets a caller of `retry-release.yml`, which re-dispatches the release,
gated, when publish lost its tag to another run (`retry-decision.sh` decides: on `main`, not already a
reconcile run, tag taken):

```yaml
  retry:
    needs: [publish]
    if: always() && needs.publish.result == 'failure'
    permissions: { contents: read, actions: write }
    uses: Mavergreen/shipyard/.github/workflows/retry-release.yml@v1
    with: { version: <the same expression publish gets> }
```

**The settled check (coalesced ingredient bumps).** A repo whose ingredients are products of other
family repos would otherwise merge a bump of X before the product between them has taken X. A repo
that wants the check adds this caller, as `.github/workflows/ingredients-settled.yml`:

```yaml
on: { pull_request: { branches: [main] }, schedule: [{ cron: "17 * * * *" }] }
concurrency:
  group: ingredients-settled-${{ github.event.pull_request.number || github.ref }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}
jobs:
  settled:
    permissions: { contents: read, statuses: write, pull-requests: read }
    uses: Mavergreen/shipyard/.github/workflows/ingredients-settled.yml@v1
    with: { mode: "${{ github.event_name == 'schedule' && 'sweep' || 'pr' }}" }
```

- **The status is `ingredients-settled`**, posted on the PR's head commit. `success`: nothing to wait
  for (not a Renovate branch, no Mavergreen ingredient changed, every other product between has caught
  up, or the PR is labelled). `pending`: waiting, and the description says on whom and for how long.
  `failure`: it could not tell (a registry or Declared state it cannot read, or the job itself could not
  run). Never a silent pass.
- **A PR labelled `urgent` or `security` is settled at once.**
- **The 24h backstop:** a bump waits at most 24 hours after the newest bumped ingredient was published,
  then goes through with a warning naming who lagged.
- **The hourly sweep** (`mode: sweep`) re-judges every open same-repo `renovate/*` PR, since a release
  elsewhere or a late label changes the answer with no event on the PR. PR mode checks only same-repo
  PRs, because a fork PR's read-only token cannot post a status. The sweep runs in the base repo with
  write permission, so it also posts `success`, "not a Renovate PR; not checked", on the head of every
  other open PR, forks included. Once the status is required, a fork PR's arrives within the hour.
- **`settle` requires the status** once this caller exists, via `required-checks.sh`.
- **The caller needs no `required` job**: a workflow whose every job is this call is exempt from the gate.

`sh "$SHIPYARD_SCRIPTS/family-graph.sh" [--from-dir DIR]` prints the family's ingredient graph
(`consumer -> ingredient`, then `DIAMOND` and `CYCLE` lines); it exits 3 when the graph is incomplete
(a repo skipped or a name unmapped, listed on stderr), though the graph still prints.

**Cannot-verify is a FAILURE, never a pass.** Where a check needs something the environment may not
have — a git checkout to ask what is tracked, `python3`, PyYAML — it fails and names what to install,
rather than skipping. A gate that passes when it did not run is the exact rot the gate exists to
prevent, and it is indistinguishable from a compliant repo in the log. The same rule applies to a
check's *output*: an "ok" that also means "there were no records to compare" is a check nobody can
trust the day the records stop shipping, so say what was compared. And **a pattern derived at runtime
must be guarded against being empty**: a glob alternative built from an empty string — `*""*` —
matches *every* string in every shell tested here, so one degenerate input turns the whole check into
a silent no-op rather than a loud failure.

**shipyard must satisfy every convention it exports.** It could not before it had a `release.yml` of
its own — the gate exits early in a repo with none — which is how a defect in check 7d stayed
invisible in the one repo whose files contain example `cmake … -B` command lines, until it reddened
two consumers within the hour it shipped.

**Check 18** reads **lines, not shell syntax**, so know its edges before you write around it:

- **Not *treated* as a call:** a whole comment line, and a bare `(` before the command. A comment
  genuinely is not a call; the bare `(` is a **deliberate blind spot** — it is what lets
  `echo "not built (cmake --build <dir>)"` through, which was the only hit in three compliant files.
  The cost is that a real `(cmake -S . -B x)` subshell is missed too; see the false negatives below.
- **Still a call, even in a quoted string or a heredoc:** anything with `;`, `&&`/`|` or a backtick
  immediately before the command. `echo "to rebuild: cmake -S . -B b; cmake --build b"` and an
  ordinary ``usage() { cat <<EOF … EOF }`` block listing commands both **fail the gate**. Telling
  those from a real call needs a shell parser. Write such prose as a `#` comment, or declare a
  `shipyard-cmake-only:<path>` deviation with the reason.
- **Known false negatives**, all deliberate, because widening would flag far more prose than calls:
  a bare subshell (`(cmake -S . -B x)`, the cost of the blind spot above), a path
  (`/usr/local/bin/cmake`), a variable (`"$CMAKE"`), and anything behind a prefix command —
  `sudo cmake`, `env FOO=1 cmake`, `command cmake`, `xcrun cmake`, `time cmake`. Each is still caught
  at configure time, where the config refuses the foreign cmake by name however it was spelled. The
  gate moves the common case earlier; it is not the only thing standing there.

**Check 22** is `check-host-tools.sh`. It scans the **whole tracked tree**, `tests/` included: every
`*.sh`, `*.bats`, `*.bash` and `*.py`, every file tracked executable, and every file starting `#!`.
Those three shapes are exactly where check 18 is blind. A tracked executable with no `#!` that holds
a NUL byte is compiled, not a script (drydock's Mach-O test fixture), and is not scanned: it can
carry no declaration. `scripts/templates/` is skipped, because
check 17 byte-compares `msc.sh` there against other repos (the other template, `base-postinstall.sh`,
is a template `build-base-component.sh` renders, filling in `@MAVERGREEN_VERSION@`, and never runs
as itself), and so is any OTHER tracked file that is byte-identical to a template there -- a consumer's own copy of it
(`build/msc.sh`, e.g.), which check 17 requires to stay byte-identical and which therefore cannot
carry its own declaration.

- **Declare in the header**, meaning after any `#!` and before the first line of code, exactly one of
  `# platform: host-agnostic` or `# platform: macOS-only -- <why>`. The reason is required. A
  declaration further down does not count, and the check says so.
- **A host-agnostic file may not run** any of `otool lipo sw_vers installer pkgutil pkgbuild productbuild
  codesign xcrun plutil hdiutil sips defaults launchctl softwareupdate system_profiler diskutil
  PlistBuddy` at command position. Extend that list, never trim it. A tool that slips through is caught
  when shipyard's Linux job fails, which is why the job exists.
- **A guarded call** in a host-agnostic file carries `# platform: guarded macOS-only call -- <the
  guard>` on the line directly above it. The comment covers that one line only: not the next one, and
  not across a blank line.
- **It reads shell with a lexer, not a line regex.** A bare `(`, a path (`/usr/bin/lipo`), a prefix
  (`sudo -u x`, `env A=1`, `command`, `exec`, `time`, `xargs`, bats' `run`), `VAR=value`, `$(`,
  backticks, `case` patterns and `{ ...; }` all put a word at command position. `command -v tool` is a
  query. A heredoc body, a multi-line single-quoted string, a comment and `name() {` are not calls.
- **Known blind spots:** a tool named through a variable (`"$LIPO"`), `eval`, a `.py` file's
  `subprocess` calls (a `.py` is lexed as if it were shell), and `*.cmake` and workflow `run:` blocks,
  which are not scripts. The check's ok line says the last one out loud.
- **Known false positives:** a `case` pattern at the start of a line (`  otool)`, `  otool|lipo)`), a
  function defined with a space (`otool () {`), and a `.py` line that merely happens to shape like
  shell (`defaults = {...}`); each is fixed by rewording the line, or by declaring the file
  macOS-only.
- **Known false negatives:** a redirection before the command (`2>/dev/null otool`), a `(a)`-style
  case pattern, a prefix wrapper other than the ones listed above (`nice`, `timeout`, `env -u X`,
  `xargs -n 1`), a `$(...)` inside a `${x:-...}` default, and `find ... -exec tool`.
- **`--strict-host` cannot see a host-agnostic suite that skips PART of itself internally** without
  exiting 77 or using bats' `# skip`.
- **Opt-in by declaring.** A repo where no script declares a host passes and prints that it has not
  adopted the split. `--required` makes that a failure. shipyard's own test suite runs it that way, so
  shipyard cannot quietly un-adopt.

**19. A repo whose CI builds must CALL the out-of-tree assertion.** `--record` before the build,
a bare call after it:

```yaml
- run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh" --record
# ... the repo's build, whatever it is ...
- run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh"
```

The assertion asks what the source tree looks like **after** a build, never how the build ran, so
one mechanism covers all six build shapes in this family and a build system nobody has invented
yet. The check requires the *call*, not a build location, and that is the whole point: the design
it replaced inspected `CMakePresets.json`'s `binaryDir`, which would have silently exempted
`clang` and `golang` — the two repos with the most in-tree build references — because they build
from shell scripts, and would have exempted by default any future repo using meson, cargo or a
Dockerfile. **Exempt-by-default is the opposite of a convention.** Forgetting `--record` makes the
assertion *stricter*, not weaker: with no manifest it falls back to "nothing untracked or ignored
may exist outside the allowlist" and says so.

Both halves are required, and the gate checks for both: `--record` on its own returns 0
unconditionally, so a repo that calls only that half has adopted the half of the contract that can
never fail. The gate matches the call *shape*, so a step name or a trailing comment that merely
spells `assert-tree-clean.sh` does not count as having called it.

**The `.mavericks-intree` allowlist**, for the in-tree writes a repo genuinely needs:

- One entry per line. Everything after `#` is a comment; the reason for the entry belongs there.
- The file must be **tracked by git**. An untracked one is ignored — with a warning — because an
  allowlist a build step wrote for itself is not a reviewed allowlist.
- An entry ending in `/` is a **prefix** match. `dist/` exempts the entire subtree beneath it, and
  nothing written anywhere under it is ever reported.
- An entry without the trailing slash is an **exact** match on a single path. `dist` allows a file
  literally named `dist` and matches nothing inside a directory of that name — so a directory
  written without its slash allows nothing at all. The script warns when an entry names a directory
  that exists on disk, for exactly this reason.
- A repo with no such file allows nothing, which is the right default.

**Prefer the narrowest entry that works**, and know what a subtree entry costs. shipyard and clang
both declare `dist/` and both run the bare assertion at the *end* of the build job: packaging,
signing and appcast therefore all run inside the exempt subtree, and nothing they
write there is checked. That is a deliberate trade — asserting last covers more of the job than
asserting before the first `mkdir` does — but it is a trade, not a freebie. A maintainer who
declares `build/` "for one file" has handed every later change a repo-wide exemption.

**20. A repo that commits `CMakePresets.json` must gitignore `CMakeUserPresets.json`.** That file
is the per-developer build-location override, beside an exported `MAVERICKS_BUILD_ROOT`. Left unignored it sits in
`git status` and gets committed by accident, pinning everyone to one person's paths. A repo with
no committed presets file has no override channel and is not asked about one.

Wire it with the reusable workflow — three lines, and it never changes when a check is added:

```yaml
jobs:
  conventions:
    uses: Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1
```

It checks out shipyard itself rather than expecting `$SHIPYARD_SCRIPTS`, so it also gates repos that do
not consume shipyard's CMake side at all (swift-toolchain builds and mirrors — no install step, no
updater, no `.pkg`). A gate only some repos can run is not a family convention.

Adding a check is cheap; adding one **without its rule here** is a trap for the next person. Land both
in the same commit.

## Running a repo's tests

- **Use the shared runner: `sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh" [ctest-preset]`.** It runs every
  top-level `tests/*.sh` and `tests/*.bats` — or `ctest` where that is the driver — so a newly added
  test file runs the day it lands. Subdirectories are fixtures and sub-suites with their own entry
  points, not tests to run.
- **The runner runs test files in parallel, one per CPU, and prints results in file order.** A test
  file gets stdin from `/dev/null` and runs in its own process group. Parallelism needs `perl` (every
  macOS and Ubuntu runner has it); without it the runner runs files one at a time, as it used to.
  `MAVERICKS_TEST_JOBS=1` restores serial runs, for a repo whose tests share a fixed path. Any other
  value that is not a positive integer is a usage error (exit 2).
- **A test that cannot run yet exits 77 to SKIP**, the same idiom as ctest's `SKIP_RETURN_CODE 77`.
  Guard on the artifact you need (`[ -d "$OUT" ] || { echo "not built — skipping"; exit 77; }`) rather
  than failing a CI run that was never going to have it. **"Cannot run" is a fact about the host, never
  a choice CI makes:** a test that executes x86_64 binaries SKIPs that half on any arm64 host,
  decided from the CPU and never by trying (see "Rosetta", above), and the acceptance job runs it on 10.9.
- **A test declares where it can run** (check 22's header line). One declared `# platform: macOS-only --
  <why>` is not run off macOS: the runner prints `SKIP <file> (macOS-only)` instead.
  `run-repo-tests.sh --strict-host` is for a job whose purpose is proving the host-agnostic half works
  on its host, as shipyard's Linux job does. Under it, every test must declare. A host-agnostic test
  that skips, whether by exit 77 or a bats `# skip`, **fails**, because "needs a Mac" is already
  declared and any other skip means broken. A run that ran no host-agnostic test fails too. It cannot be
  combined with a ctest preset.
- **`bats` is required, not optional.** `install@v1` installs it on any runner that lacks it, so a
  `.bats` file with no bats means a broken environment — `run-repo-tests.sh` reports **FAIL**, not
  SKIP. A skipped assertion is one nobody is checking, which is the hole that let two tests rot.
  Working locally without bats: `brew install bats-core` (or your platform's package).
- **An assertion must be able to fail — on 10.9 too.** On bash < 4.1 (10.9's `/bin/bash`, which
  pkgsrc's bats runs under) a failing `[[ ]]` that is not a test's last command does not fail the
  test, and on any bash a bare `! cmd` never trips errexit: both read as checks and check nothing.
  End them `|| false` (or use `run ! cmd`). `check-shell-portability.sh` bans the bare forms; it found
  seventeen in shipyard and fourteen in ed25519, all green on 10.9 whatever the code did.
- **A subshell's failure must be read, or 10.9 ignores it.** 10.9's `/bin/sh` is Apple's bash
  3.2.53. Under `-e` it does not stop when a `( … )` subshell or a `(( ))` command fails and nothing
  reads its status, and no ERR trap fires: at the top level, redirected, as the last item of an `&&`
  or `||` list or of a pipeline, and inside an `if`/`for`/`while`/`case` body, a `{ }` group or a
  function unless it is the function's last command. bash 4.0 and later, and Apple's patched
  3.2.57 on modern macOS, stop on every one, so no Linux or modern-macOS run can show it; swift's
  release gate in the guest discarded its verdict three runs running. `check-shell-portability.sh`
  refuses such a subshell in every tracked `*.sh` and `*.bats` and in the `run:`/`prepare:` text
  of every step that runs in the guest (`uses: Mavergreen/mavericks-vm`, or `shell: mavericks`).
  It passes one that is followed by `||`, `&&`, `|` or `&`, is an `if`/`while`/`until` condition
  or negated, is followed by a command that reads `$?`, is a function's body or last command, or
  is the last command of a subshell, a `$( )` or the script. The fix: end it `|| exit 1`
  (`|| return 1` in a function) when its body is one `&&` chain of commands. When the body is a
  sequence that relies on `-e`, add `[ $? -eq 0 ] || exit 1` on the next line instead, because an
  `||` after a subshell switches `-e` off inside it on every shell (`( false; echo x ) || exit 1`
  prints `x` and exits 0). Ordinary `run:` steps are not read: a GitHub runner's bash is 4 or
  later and runs them `-e -o pipefail`, and the family has no 10.9 runner. Findings that predate
  the rule are grandfathered per path (`unchecked-subshell <repo> <path>`, below) and warn.
  **Revisit when** the 10.9 guest's `/bin/sh` is no longer Apple's bash 3.2.53, or a masked failure
  turns up in something the check lets through.
- **A crash is not a pass, even when it exits 0.** On 10.9, whose `sh` is bash 3.2, a script under
  `set -eu` that dies on an unset variable (or a null `${x:?}`, or a bad substitution) exits **0** if
  an EXIT trap then succeeds, as every test's `trap 'rm -rf "$T"' EXIT` does. So the runner does not
  believe a `*.sh` test's status alone: when bash says the file's own shell died that way (the line
  names the file, or a `tests/lib` helper it sources), the file FAILS. A child that died, and whose
  status the test checked, is not the test's death. The runner holds itself to the same rule. A test
  run by hand outside the runner has no such net: read its last line, not only its exit status.
- **Never hand-enumerate test files in CI.** That is how `macports-legacy-support` ended up with nine
  test files it had not run since each was written — two of which had rotted: one asserting Renovate's
  pre-migration `fileMatch` key, one checking an `.icns` filename that changed when the repo was
  renamed. Neither was a product bug; both were invisible because nothing ran them.
- **Declare a slow test's inputs, and key reuse by content.** Rule: work may be skipped only when
  its inputs are declared exactly. Put `# inputs: <glob> [<glob> ...]` in the test's header comment
  block (repeat the line as needed). Globs are repo-relative and follow symlinks. `*` and `?` stay
  inside one directory; `**/` matches zero or more directories, so `src/**/*.c` includes
  `src/main.c`, and a bare `**` matches everything below. A glob that matches nothing means no key,
  and so does a bare directory (`src` names no file; write `src/**`). A name that starts `$VAR/`
  names a tree under the directory in that environment variable; an absolute path or a `..`
  segment is refused, and a header that names no input gives no key. Any path segment named `mc`
  or `ModuleCache`, and any file ending `.pcm`, is
  never keyed, so do not name a source directory `mc`. Source `"$INPUT_KEY_LIB"` for `input_key`
  and `input_key_explain`: the runner exports it. Outside the runner, set
  `INPUT_KEY_LIB="$SHIPYARD_SCRIPTS/lib/input-key.sh"` and source that. The key also covers,
  undeclared, the declaring file, the helper, the tools (`CC CXX AR NM LIPO LD OTOOL` and any in
  `SHIPYARD_KEY_TOOLS`), their macOS package receipts, the SDK and the host. Each tool variable
  must be a single path without spaces: `CC="ccache clang"` gives no key, because keying `ccache`
  would miss the `clang` it runs.
- **A test declares everything it reads, build output included.** Rule: tests that read build
  output must have that output in their key. A test that reads a fixture declares the fixture's
  inputs (its `# inputs:` globs); one that reads another directory of build output declares
  `$VAR/**` for the directory it reads. A `.sh` test that skips any case internally must not
  declare `# inputs:`, or must exit 77 when it skips: its exit 0 would record a full pass it did
  not earn.
- **CACHED is a third result.** A test is eligible for CACHED only if its header has an `# inputs:`
  line naming at least one input. When its key already holds a full pass, the runner does not run
  it and prints `CACHED <file> (key <12 hex>)`. **CACHED is never PASS or SKIP**: it is counted and
  reported separately. A key that cannot be computed just runs the test, whose result line ends
  `(no input key: <reason>)`. A bats file that skipped any case records no pass. CI and
  `SHIPYARD_NO_CACHE` (any non-empty value) neither read nor record passes, and
  `SHIPYARD_NO_CACHE=1` runs everything by hand.
- **Share a build between tests as a fixture.** Rule: one build, many readers, never six builds of
  one library. A fixture is `tests/fixtures/<NAME>.fixture.sh`, with its own `# inputs:` lines (a
  fixture with none is refused). It runs as `sh <script> SRC OUT`: `$1` is SRC, the repo root, `$2`
  is OUT, the new directory to build into, and its working directory is SRC. A test calls
  `fixture_path NAME` and uses the directory it prints. Entries live under the cache root
  `${XDG_CACHE_HOME:-~/.cache}/mavergreen` (`SHIPYARD_CACHE_ROOT` overrides it), keyed by content
  and read-only once published, so every worktree of a repo shares them. Eviction: entries unused
  for 7 days go first, then the least-recently-used until the cache is under 20 GB;
  `SHIPYARD_FIXTURE_MAX_AGE_DAYS` and `SHIPYARD_FIXTURE_CAP_KB` override. Build scratch counts
  toward that cap, so a big build in flight makes the cap evict entries still in use more readily.
  Scratch older than `SHIPYARD_FIXTURE_WAIT` (default 7200 seconds) is reclaimed unless a live
  process on this host holds its lock, and a build whose scratch was reclaimed fails rather than
  publish. With `SHIPYARD_NO_CACHE` set, `fixture_path` builds fresh and never touches the cache.
  `fixture_lookup NAME` prints the published entry for the current key and stamps it used, or
  returns 1. It never builds, and it always returns 1 in CI, under `SHIPYARD_NO_CACHE` and under
  `SHIPYARD_FIXTURE_HONESTY`. **Never put a module cache in a fixture.** A Clang module records
  the absolute path it was built at, so `mc`, `ModuleCache` and `*.pcm` are always excluded from
  keys, and each test keeps its own module cache outside every fixture.
- **The release run does everything in full and proves declarations.** Rule: if inputs are declared
  rigorously, the release run catches the rest. Every test sees `SHIPYARD_TEST_DEPTH`: the caller's
  value, else `subset` in CI and `full` elsewhere. At subset depth passes are never recorded. A
  repo's release run sets `SHIPYARD_TEST_DEPTH=full` and `SHIPYARD_FIXTURE_HONESTY=1` (each repo
  adopts this in its release workflow); honesty mode builds each fixture from a copy holding only
  the declared repo inputs, so an undeclared input fails the build there instead of silently
  keying a stale pass. In CI the runner points the cache root at
  a directory inside the run's results, so fixtures are shared within a run and go with it.
- **A test that needs macOS runs in the release run's 10.9 guest on a Linux host.** Rule: a
  macOS-only test that runs in no job proves nothing. A test that cannot run there stays a local
  pre-release check, and its header names the trigger that moves it into the guest. The guest
  installs the pinned toolchain packages on every run, which also proves they install on 10.9.
  **Revisit when** that install takes more than 15 minutes or 25% of the job, and add a cached
  toolchain layer.

## Cutting a release

**`sh scripts/cut-release.sh REPO`** cuts a release of `Mavergreen/REPO`, by a human or an agent alike.
It refuses while a run of the repo's `release.yml` is queued or running on the ref; dispatches
`release.yml` on `main` (`--ref` for another), passing whichever publish-anyway input that workflow
declares (`local_release`, `repackage` or `release`) as `true`, or dispatching plainly where it
declares none; watches the run to its end; and prints the tag and URL it published. It fails when
the run fails, naming the failed jobs, and when a requested publish published nothing. `--if-needed`
dispatches plainly and lets the repo's own logic decide whether anything needs publishing.

Use it rather than `gh workflow run` by hand: the repos' dispatch inputs differ today (six shapes
across eleven repos on 2026-10-18), so the right `-f` is per repo, and a re-run of a failed release
loses the ref shipyard's install action reads, so fix and cut again instead. The flag day (P6)
replaces those inputs with one, `force_publish` with a required reason, enforced by the gate;
`cut-release.sh` then takes the reason.

**Don't change workflow files on main while a publishing release run is in flight.** A run's token
can't create a tag on the older commit it built once main's workflows have changed under it: rust's
1.99.1-mavericks.3 publish failed with a 403 because a PR that changed workflow files merged during the
run (2026-10-18). Let the release finish first; if it already failed that way, dispatch it again
from main (`cut-release.sh`), as publish-release's error says.

## Creating a family repo

An agent may create the GitHub repo, with the maintainer's permission for that repo, and only
through `scripts/setup-family-repo.sh`, so every repo starts with the same settings:

1. `sh scripts/setup-family-repo.sh create NAME "DESCRIPTION" KIND SUBJECT...` makes
   `Mavergreen/NAME`, empty and **public**, and writes the family's settings: issues and projects on,
   wiki off, every merge method and auto-merge allowed, Actions' token read-only and unable to approve
   pull requests, and its topics (see "Repository topics", below).
   Public is not a preference: on the org's free plan an organization secret never reaches a private
   repo, so a private product's `vm-test` gets an empty `MAVERICKS_VM_KEY` and its publish has no
   `SPARKLE_PRIVATE_KEY` (python-315 and make, 2026-10-18).
2. Push the history to a branch first and let CI go green there (see "Propose a branch when only CI
   can prove it"), then push `main`. A workflow whose triggers all name `main` runs on no other
   branch, and GitHub lists no workflow until one has run: so `actions/workflows` counting 0 and
   `workflow_dispatch` returning 404 before `main` exists is expected, not a stuck repo (dmg-codecs,
   2026-11-26). Only a workflow that triggers on the first-push branch can go green there.
3. `sh scripts/setup-family-repo.sh settle NAME` again: with `main` there, it moves the open PRs based
   on the first-push branch to `main`, makes `main` the default branch and protects it, requiring what
   `scripts/required-checks.sh` prints for `main`'s workflow files: each PR workflow's
   `required (<stem>)` and the conventions job, where a caller exists (name the checks instead to
   choose; a PR workflow with no such gate makes settle fail). Without that protection auto-merge is
   inert (see Renovate, above).
   Delete the first-push branch only after this: deleting a PR's base closes the PR, and Renovate
   reads that as a rejection and ignores the update (python-315 and make, 2026-10-18).
4. By hand, since GitHub's API cannot set them, as the script reminds you: Write on the org's
   `mavericks-vm-images` package for a repo whose workflow runs `Mavergreen/mavericks-vm`, and the
   `mavergreen-pins-bot` installation for one that runs the pins bot.
5. No secrets: the repo already sees the org's `SPARKLE_PRIVATE_KEY`, `MAVERICKS_VM_KEY` and
   `PINS_BOT_PRIVATE_KEY`, because it is public. Do not tell the maintainer to set any.

`settle` is idempotent, so it also brings an existing repo back in line;
`sh scripts/audit-repo-settings.sh` lists every repo that has drifted.

### Repository topics

**Every family repo carries GitHub topics that say it is ours, what kind of thing it is, and what it
is**, so someone searching GitHub for a Mavericks build of a tool finds it. GitHub itself holds each
repo's topics; shipyard holds only the rule, in `scripts/repo-topics.sh`, which prints the lists below
and checks a repo's set.

- **Required, all five family topics:** `mavergreen`, `mavericks`, `macos`, `osx`, `retrocomputing`
  (the spellings people search; `mavericks` is the one 10.9 spelling in use).
- **Required, exactly one kind topic:** `toolchain` (a compiler, runtime or build tool others build
  with), `library` (linked into other programs), `cli` (a command a user runs), `desktop-app` (a GUI
  or menu-bar app), `system-extension` (extends the OS: a kext, filesystem, codec, root certificates,
  CPU emulation), `build-infrastructure` (the family's own build, packaging, CI and mirror machinery).
- **Expected, two to six subject topics** saying what the software is: the upstream's name, its
  language, its domain (`openssh` `ssh` `sftp`; `ripgrep` `grep` `rust`). Not a product short name
  (`go126`). A repo with none passes with a warning.
- **Refused:** a retired spelling of a family topic (`macosx`, `mac-os-x`, `osx-mavericks`,
  `macos-mavericks`, `macosx-mavericks`, `osx-10-9`, `macos-10-9`), and anything outside GitHub's form:
  `a-z`, `0-9` and `-`, starting with a letter or digit, at most 50 characters, at most 20 per repo.
- **Exempt:** `.github`, the org's profile repo.

`create` takes the kind and the subjects and adds the family topics, refusing before it creates
anything when the set breaks the rule. `settle` ends by reading the repo's topics and exits 1, naming
`gh repo edit Mavergreen/NAME --add-topic ...`, when they break it. `audit-repo-settings.sh` reports
every repo whose topics break it, from the one `gh repo list` it already makes. **Revisit when** a
repo fits no kind, or two kinds equally (add a kind, or split the repo), or when GitHub's own topic
search shows the family topics are not the ones people use.

## New-project checklist

1. `.github/renovate.json` (that path; see "Renovate & automerge"): extend shipyard; add the upstream `customManager` + patch/minor rules; ensure a
   PR check exists (or set `ignoreTests: true` if no build). For *prompt* automerge, enable **Allow
   auto-merge** AND add **branch protection requiring the build check** — both are needed, and
   `setup-family-repo.sh settle` writes both (see "Creating a family repo").
2. `comment-reasons` (one recognised tag per line: `platform`, `spec`), from the first commit — see
   "Comments cite a reason", above. A new project has no comment debt to sweep, so it does not start by
   writing file headers explaining what the code does and sweeping them out later; it starts with the
   file in place and check 15 already green.
3. `INGREDIENTS.md` `## Versioning` declaring the product's scheme (check 40; see "Versioning");
   `UPSTREAM_VERSION` (bare); `/VERSION` in `.gitignore`, and `.superpowers/` and `.idea/` there too (check 27;
   see "Where superpowers working files go").
4. `build/lib.sh` (`upstream_version()`), `build/version.sh` — copy from golang; call
   `$SHIPYARD_SCRIPTS/release-notes.sh` directly from `release.yml` (see Release notes, above) — do not
   copy `build/release-notes-file.sh`, which is legacy with zero product callers.
5. `release.yml`: pick a release model; three triggers; a `ver` step that takes the version from
   `release-version.sh` with the non-main guard; a `version-check` job on `ubuntu-latest`, in the
   `needs:` of every macOS job and the publish job (fleet's `version-derived` and `version-check-job`); a `publish` job calling `publish-release.yml@v1`; the `concurrency:` block from "Release workflow" above — group keyed on `github.run_id`,
   `cancel-in-progress` naming `pull_request`. (Not `cancel-in-progress: false`: it protects the
   RUNNING run, not the QUEUED one, and the gate rejects it.)
6. `build/upstream-release-notes-url.sh` (a port: where upstream's notes for a version live — see
   Release notes); no `release-notes/README.md`, since each change adds a
   `release-notes/next/changes/<slug>` file of one sentence, checked by `check-release-sentence.sh` (see Release notes), never a prose
   `release-notes/<TAG>.md`; Sparkle updater target. (`SPARKLE_PRIVATE_KEY` is an org secret the
   new repo already sees, being public -- set nothing; see Sparkle updater.)
7. Choose the upstream-verification method; note it if it deviates from a sibling.
8. If the repo bakes in build ingredients (anything it's built WITH, not the upstream it ports): make
   each pin a **file**, give each a Renovate customManager, add the `repackage-on-ingredient-bump`
   caller, and record the lot in `INGREDIENTS.md` — including any ingredient you deliberately left
   untracked and why. No file-based ingredient pins → no caller (say that in `INGREDIENTS.md` too).
   A tool a build or test only installs (a test's compiler, longboat) is pinned the same way, with a
   Renovate manager but no repackage, and listed as CI only; check 28 fails a fetch of whatever is
   newest. Where a repackage trigger or a cache key watches `components/**`, exclude that pin
   (`'!components/longboat/**'`), or its every bump cuts a release and empties the cache (rust,
   2026-10-18).
   Wire `ingredient-notes.sh` into the notes step and `check-ingredient-pins.sh` into CI so releases
   state which ingredient moved.
9. Call `check-family-conventions.sh` in CI, and run the suite with `run-repo-tests.sh`. The gate fails
   on: no `concurrency:`; test files nothing runs; no `INGREDIENTS.md`; a Renovate key the preset
   already sets; a release that publishes no notes body; a release body not built by `release-notes.sh`
   (check 14 — `--generate-notes` no longer passes).
10. Check in `.claude/settings.json` pointing at the `mavergreen` marketplace (hosted in
   `mavericks-shipyard`) so contributors' agents load these conventions — do NOT copy the SKILL.md:
   ```json
   {"extraKnownMarketplaces": {"mavergreen": {"source": {"source": "github", "repo": "Mavergreen/shipyard"}}},
    "enabledPlugins": {"mavergreen@mavergreen": true}}
   ```
   **That file alone loads nothing.** It registers the marketplace and enables the plugin, but since
   Claude Code 2.1.195 a project setting does not *install* a plugin from an external source — so a
   fresh clone, a new repo and a new contributor all get no conventions, silently. Each contributor
   installs once, at **user** scope, which then covers every family repo:
   ```sh
   claude plugin install mavergreen@mavergreen --scope user
   ```
   and turns on auto-update for the marketplace (`/plugin` → Marketplaces → mavergreen → Enable
   auto-update; it is off by default for third-party marketplaces). Do NOT install at project scope:
   it covers only that one path, it pins whatever version was current, and `plugin uninstall --scope
   project` later rewrites this tracked settings file (it drops the `enabledPlugins` entry).
   `plugin.json` deliberately has no `version`, so every push to shipyard's `main` is an update —
   with one pinned, contributors got an update only when someone remembered to bump it (three bumps
   against ten-plus skill edits left installs 200 lines behind).
11. Copy `$SHIPYARD_SCRIPTS/templates/msc.sh` to `build/msc.sh` and commit it — the gate checks it
   **verbatim**, so never edit your copy; fix the template in shipyard instead.
12. Use `shipyard-cmake` / `shipyard-ctest` / `shipyard-cpack` everywhere — workflows and `build/*.sh`.
   No plain `cmake`, and nothing that reads `~/.cmake/packages`; both are gate failures.

   **When a human has to act, in general.** A marketplace's catalog refreshes only three ways: the
   background auto-update task (shortly after session start), an explicit `claude plugin marketplace
   update <name>` / `/plugin`, or installing `plugin@marketplace`, which forces one. Auto-update is ON
   for Anthropic's own marketplace and OFF for every third-party and local one — ours is third-party,
   which is why the toggle is a step at all. It cannot be set from a repo: the per-marketplace
   `autoUpdate` field is honoured only in MANAGED (enterprise) settings. So someone must act when:
   - a contributor is new to the marketplace (install once, enable auto-update once);
   - the plugin declares a `version` (nothing ships until it is bumped — hence ours has none);
   - a change is needed in the CURRENT session (refresh, then `/reload-plugins` or restart; `-p`
     sessions can reload only on 2.1.260+);
   - refresh is suppressed — `DISABLE_AUTOUPDATER`, `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC`, a
     seeded plugin dir, managed settings blocking the marketplace, or being offline.
   Docs: code.claude.com/docs/en/discover-plugins, /plugins-reference, /plugin-marketplaces.
13. Declare release state (see "A release is a declared state, not an event" above): add a
    `## Declared state` section to `INGREDIENTS.md` (`- upstream: UPSTREAM_VERSION`, or the version
    file the product commits if it is its own source); call `release-state-record.sh --notes-file
    dist/RELEASE_NOTES.md --digest "$(release-state.sh)"` in the build job, BEFORE
    `sign_and_appcast.sh` — never at publish time; mark the repo's existing release once, with
    `release-state-record.sh --tag T --digest "$(release-state.sh --ref T)"`, so the backstop's first
    night finds it (a version match will NOT be inferred on your behalf); **if the upstream is not
    `UPSTREAM_VERSION`** (container-tools, tailscale, golang), set `$MAVERICKS_UPSTREAM_FILE` in
    **both** places state is rendered — the `release.yml` step that calls `release-state.sh`, and the
    `reconcile.yml` caller's `upstream-file:` input — because `release-state.sh` exits 2 when the
    declared `upstream` is not the file `version.sh` reads, so setting it for `version.sh` alone
    hard-fails the backstop nightly from its first run (the one alternative: a repo whose upstream
    is a committed pin `version.sh` never reads directly — ca-certs, ed25519 — declares `upstream`
    as that pin instead, with a tracked `build/derive-upstream-version.sh` naming both files; see
    "A release is a declared state, not an event" above); add the ten-line
    `reconcile.yml` caller **with its own `permissions: {contents: read, actions: write}`** — a called
    workflow may not ask for more than its caller grants, so a stub that omits them leaves the
    backstop unable to read state or
    dispatch, failing as silently as the lost release it exists to catch (the family already
    documents this trap in `scan-for-key.yml`'s header; say it here too, because this is the caller
    people will copy); do not add a `tags:` trigger — tags are retired as an input, and dispatch
    covers every case they served (`gh workflow run … --ref main`).
14. If it ships a `.pkg`: register its short name, pkg identifier and repo in shipyard's
    `scripts/product-names` first; stage
    everything under `usr/local/mavergreen/<short name>/`; get the install scripts and manifest from
    `stage_product.sh` (product-specific steps as hooks); wrap with `set_install_floor.sh`, which
    adds `dev.mavergreen.base`. See "Install layout and identity".
15. Configure through the shipyard presets or `-DCMAKE_TOOLCHAIN_FILE=<shipyard>/MavericksToolchain.cmake`,
    never an SDK by hand; a build that calls the compiler itself passes
    `-isysroot "$(sh "$SHIPYARD_SCRIPTS/fetch_sdk.sh" --arch <arch>)"`. See "SDK pinning".
16. **Before the first push, rewrite the local history into clean, sequential commits** — each one a
    step a reader can follow in order, each building and passing, with the working-it-out (fixups,
    reverts, review rounds) folded in. Show the maintainer the resulting `git log` and push only on their
    okay (maintainer, 2026-09-26: "I will always want this before initial push"). The first push fixes
    the history for good; a repo that has already been pushed is never rewritten.

## Consolidation backlog

The family is mid-consolidation: each item below replaces per-repo machinery with one shared
implementation. The detailed spec was a superpowers working file, kept only in the maintainer's
untracked checkout, so this list is the durable half. **When you land one, strike
it here.** A silently dropped increment is how the family drifted in the first place.

- [x] Shared scripts dir (`$SHIPYARD_SCRIPTS`), shared test runner, conventions gate — done 2026-07-30
- [x] Reusable `publish-release.yml` — done 2026-07-30; all seven repos publish through it
- [x] Promote `version.sh` / `lib.sh` / `release-notes-file.sh` into shipyard — done 2026-07-30
- [x] One publisher — done 2026-07-30 with increment 2. The two version *models*
      (derive-from-tags vs committed `VERSION`) remain, and are a real design question, not drift
- [x] Automerge policy stated in the preset — done 2026-07-30. **Ship-if-green**: patch, minor and
      major automerge once the build passes; fix forward in a `-mavericks.N+1` release. Exceptions
      only where a bad bump would build fine and be wrong, and the gate demands the reason
- [x] **Remove `ed25519-sign -s`** (the key as an argv) — done 2026-09-11 (mavericks-ed25519
      3efe029), once `sign_and_appcast.sh` passed the key with `-f -` on `main` (7369bd2) and
      ed25519 20221003-mavericks.4 had shipped `-f`; shipyard v1.0.151 signed through that path.
      The *release* dropping `-s` is the next ed25519 release after 3efe029
- [x] **Every signing product calls `scan-for-key.yml`** — done 2026-09-11: openssh, tailscale,
      legacysupport, swift-runtime, porthole, golang, container-tools, clang, magic-trackpad2 and
      shipyard. `require_key_scan.sh` now refuses a signed release with no scan record, and
      `check-family-conventions.sh` (check 12) fails a repo that signs without the job. compat is
      exempt by omission: it is not on GitHub
- [x] One release-notes generator for the family (`release-notes.sh`), one shape, gaps fatal rather
      than silent — done 2026-09-11
- [x] Per-repo migration onto the generator (13 product repos plus shipyard itself, swift-runtime
      first) — done 2026-09-12. Every `release.yml` in the family now calls `release-notes.sh`
      directly; `release-notes-file.sh` is legacy, with zero product-repo callers (shipyard retains the
      wrapper and its test until the wrapper is retired). See Release notes,
      above, for the per-repo `--product`/`--line`/`--min-os` decisions this migration recorded and the
      three generator defects it found and fixed
- [x] **The three enforcement layers** — gate (`check-family-conventions.sh` check 14: does a repo's
      PR actually wire `release-notes.sh`), publisher (`check-release-notes.sh` inside
      `publish-release.yml`: does the body about to publish have the family shape), conformance
      (`check-artifact-conformance.sh`'s `notes` check: does the appcast agree with the body) — done
      2026-09-12. See Release notes, "Three enforcement layers", above
- [x] `previous-release-tag.sh --tag-glob` closed the self-upstream baseline gap — done 2026-09-12.
      shipyard, porthole and magic-trackpad2 now get a real compare link and `### Build ingredients`
      section from their own tag shape. See Release notes, above
- [x] swift-runtime's `build.sh` pin `SWIFT_TAG` no longer reads as falsely *removed* now that it is a
      derived expression rather than a literal — done 2026-09-12: it reports
      `still used, now computed rather than pinned (was <old value>)`, and never opens a
      `### Build ingredients` section by itself. See Release notes, above
- [x] **Retire the flag-day migration** — done 2026-09-24, ahead of its exit condition: with no
      users, nothing needed migrating, so the retirement code went from shipyard and every product
- [ ] **North star, not yet designed:** should a product repo carry build machinery at all? One
      declarative config per repo (upstream, verification, binaries, ingredients, updater) that
      shipyard turns into the build, package, release, and checks — a repo that cannot express a
      difference cannot drift into one. The hard part is where genuine difference lives
      (container-tools has no single upstream; swift-toolchain ships no end-user `.pkg`)

## Common mistakes

- Telling the maintainer to add `SPARKLE_PRIVATE_KEY` or `MAVERICKS_VM_KEY` to a repo → they are org
  secrets every public repo already has; a repo-level copy would shadow the org's.
- Hardcoding the upstream version in a test → self-blocks the next Renovate automerge.
- `ignoreTests: false` (default) but no PR check → automerge **stalls forever**. Add the `pull_request`
  gate or set `ignoreTests: true`.
- Auto-cutting on main with `cancel-in-progress: true` → a rapid second push cancels the release mid-flight.
- Copying an older repo's **shared-group** `concurrency:` block → a queued publishing run is evicted by
  the next arrival and its release silently never happens: no tag, nothing red. Key the group on
  `github.run_id` so a run that can publish is alone in it.
- Adding a PR trigger without the `rel=no unless main` guard → a PR build tries to publish.
- Committing `VERSION`, or building assuming it exists → it's gitignored/workflow-written.
- Reaching for a PAT to create the release tag → `publish-release.yml` mints it under `GITHUB_TOKEN`.
- Pushing a workflow change to a product while one of its release runs is in flight → that run's
  publish fails `403 Resource not accessible by integration` creating the release. `GITHUB_TOKEN`
  may not create a tag on a commit whose `.github/workflows/` differ from the default branch's, and
  your push just made them differ. Nothing is published and no tag is left; re-dispatch from the new
  `main`. (openssh 9.9p2-mavericks.4, 2026-09-11: re-running the failed job fails the same way.)
- Vendoring shipyard or pinning its action to a SHA → consume `@v1` via the install action.
