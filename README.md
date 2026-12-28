# shipyard

Build goop for Mac OS X 10.9 Mavericks.

Features: yes. Whatever helps a build on 10.9, modern macOS or Linux produce the same thing.

## Install (once)

Install the [Mavergreen CMake product](https://github.com/Mavergreen/cmake/releases) first, then
shipyard. Shipyard's installer checks that CMake meets the release pinned in
[`components/cmake/version`](components/cmake/version); an absent or older product is refused.
For a first install, download both current packages into separate directories:

```sh
gh release download -R Mavergreen/cmake --pattern '*.pkg' --dir cmake-pkg
gh release download -R Mavergreen/shipyard --pattern '*.pkg' --dir shipyard-pkg
sudo installer -pkg cmake-pkg/cmake-*.pkg -target /
sudo installer -pkg shipyard-pkg/mavericks-shipyard-*.pkg -target /
```

Shipyard's modules, scripts and launchers land in `/usr/local/mavergreen/shipyard`.
CMake lives separately in `/usr/local/mavergreen/cmake`. Nothing goes in `/usr/local/bin` but the
family's `mavergreen` helper.
The helper links three commands into `/usr/local/mavergreen/bin`, which the pkg puts on every login
shell's `PATH` through `/etc/paths.d/mavergreen` (open a new terminal to pick it up):

```
/usr/local/mavergreen/bin/shipyard-cmake
/usr/local/mavergreen/bin/shipyard-ctest
/usr/local/mavergreen/bin/shipyard-cpack
```

**Configure your projects with `shipyard-cmake`.** It launches the sibling CMake product after
appending shipyard's prefix to `CMAKE_PREFIX_PATH`, so your own search paths still take precedence.
`shipyard-ctest` and `shipyard-cpack` launch that product's matching tools. The bare names
`cmake`, `ctest` and `cpack` stay out of the family's link farm.

On macOS, `MavericksShipyardConfig.cmake` accepts only a CMake product paired with an installed
shipyard and at least the pinned upstream version; it names a foreign or older CMake when refusing it.
Existing build directories keep regenerating through compatibility links at
`shipyard/bin/{cmake,ctest,cpack}`. If the CMake product has been removed, the launchers print its
release URL and ask you to install it.

In GitHub Actions, `install@v1` verifies and installs the pinned CMake package before shipyard.
Consumers keep using the same action and `shipyard-*` commands.

The pkg also keeps itself current: its updater checks daily and installs each new release. The same
pkg works on Intel, on Apple Silicon and on 10.9.

GUI tools that want a CMake executable (CLion, VS Code's CMake Tools, Xcode wrappers), launchd jobs and
anything else that never runs a login shell do not see `paths.d`: point them at
`/usr/local/mavergreen/bin/shipyard-cmake`. The shared presets live at
`/usr/local/mavergreen/shipyard/share/cmake/MavericksShipyard/mavericks-presets.json`.

**HTTPS in the CMake product comes with its openssl35 release.** Before it, `file(DOWNLOAD https://…)`
and HTTPS `FetchContent` fail with "Unsupported protocol"; [CMake's README](https://github.com/Mavergreen/cmake#readme)
says which release. Fetch a build's own sources pinned either way, with shipyard's `mavericks_fetch.sh`,
`clone_pinned.sh` or `fetch_pinned_source.sh`.

If you have a machine that ran an older shipyard, `rm -rf ~/.cmake/packages/MavericksShipyard` once.
Nothing reads it any more.

A machine that had shipyard installed before it moved under `/usr/local/mavergreen` still has the old
layout, which no installer removes and whose `/usr/local/bin/shipyard-cmake` comes first on `PATH`.
Remove it by hand, once:

```sh
sudo rm -rf /usr/local/mavergreen-shipyard /usr/local/bin/shipyard-cmake /usr/local/bin/shipyard-ctest /usr/local/bin/shipyard-cpack
```

CMake.app (`cmake-gui`) uses its own bundled CMake and cannot be pointed at the launcher.
It can open a build directory first configured with `shipyard-cmake`.

### Developing shipyard itself

`--install` is for working on shipyard, not for consuming it. Build and install into a prefix of your
own:

```sh
shipyard-cmake -S . -B build
shipyard-cmake --install build --prefix "$HOME/.local/opt/shipyard-dev"
```

Then point a consumer at the dev copy for one configure, without disturbing the installed pkg:

```sh
CMAKE_PREFIX_PATH="$HOME/.local/opt/shipyard-dev" shipyard-cmake -S . -B build
```

The launcher appends the installed shipyard prefix after your `CMAKE_PREFIX_PATH`, so the dev copy
wins for that command. The dev prefix does not need a CMake product of its own.

### Developing shipyard on Linux

You can work on shipyard without a Mac: edit its scripts, run its gates, and run every suite that does
not need Apple tools. On Debian or Ubuntu:

```sh
sudo apt-get install bats cmake python3-yaml jq
sh scripts/run-repo-tests.sh --strict-host      # every host-agnostic suite; a skip counts as a failure
sh scripts/check-family-conventions.sh          # the gate every product repo runs
```

**What you cannot do on Linux** is anything that inspects an Apple artifact: shipyard-cmake, the updater,
and the `lipo`/`otool` assertions on real Mach-O files. The pkg seams are not on that list: they run on any
host, through stevedore. There is no Linux shipyard-cmake. On Linux, shipyard's CMake config accepts any
`cmake`, because there is nothing else to demand. Those suites are listed in `tests/maintainer-tests`, which the maintainer runs by hand on a 10.9 box and a modern Mac.

**How to tell which is which:** every script and test says so in its header, and check 22 enforces it:

```sh
grep -rl '^# platform: macOS-only' scripts tests   # the Mac-only half, each with its reason
```

`--strict-host` lists each macOS-only suite as `SKIP ... (macOS-only)` and ends with a count. The same
command runs in CI on ubuntu-latest (`.github/workflows/linux-host.yml`), and a release does not
publish unless it passes.

Consumers get the same half in their own Linux jobs: `install@v1` on a non-macOS runner exports
`SHIPYARD_SCRIPTS` and `MavericksShipyard_DIR`, and `find_package(MavericksShipyard)` resolves with any
cmake.

## Use

In your `CMakeLists.txt`:

```cmake
project(foo LANGUAGES C OBJC)

find_package(MavericksShipyard REQUIRED)
include(Mavericks)

add_executable(foo ...)
mavericks_assert_binary_compatible(foo)
```

In your `CMakePresets.json`:

```json
{
  "version": 6,
  "include": ["/usr/local/mavergreen/shipyard/share/cmake/MavericksShipyard/mavericks-presets.json"],
  "configurePresets": [
    { "name": "x86_64", "inherits": "mavericks-x86_64" },
    { "name": "arm64",  "inherits": "macos-arm64" }
  ]
}
```

In your `.github/workflows/*.yml` (if applicable):

```yaml
- uses: Mavergreen/shipyard/.github/actions/install@v1
```

To install other family products in the job, name them: `with: { products: "go127-cross@1.27.4-mavericks.4" }`
(whitespace-separated `SHORT@TAG`). Each comes from its release, with whatever it requires, and macOS
runners only; a non-empty `products` on any other runner fails.

A workflow with several jobs should install the same shipyard in each: `@v1` resolves per job, so a
release landing mid-run splits them. The action reports what it installed as its `version` output (and
`SHIPYARD_VERSION`); publish it from the first job and pass it on with
`with: { version: "${{ needs.build.outputs.shipyard_version }}" }` to install exactly that `X.Y.Z`.

Then build, and test:

```sh
shipyard-cmake --preset x86_64    # on any host
shipyard-ctest --preset x86_64
shipyard-cpack --preset x86_64    # where the product packages with CPack
```

On macOS, a foreign or too-old CMake is refused by `find_package(MavericksShipyard)`, with a
message naming the minimum version and `shipyard-cmake`. On Linux, any CMake may configure it.

## Sparkle

Configure a keypair with
[ed25519](https://github.com/Mavergreen/ed25519).

In your `CMakeLists.txt`:

```cmake
include(MavericksSparkle)
mavericks_add_updater_app(
  PRODUCT       foo
  ICON          updater/foo.icns
  CONFIRM_TITLE "Foo updated"
  CONFIRM_BODY  "Foo was updated in the background."
)
```

`foo` is the product's short name in shipyard's `scripts/product-names`; the app (`foo-updater.app`),
its bundle id and its feed are derived from that line.

## SDK declaration metadata

Some Objective-C source needs a declaration the 10.9 SDK lacks, such as `NSArray`'s lightweight
generic parameter. Recaulk ships recipes for those edits as data
(`/usr/local/mavergreen/recaulk/share/sdk-metadata/recipes.json`, schema 1); `MavericksSDKMetadata`
applies them without touching the SDK:

```cmake
include(MavericksSDKMetadata)
mavericks_materialize_sdk_metadata(overlay
  SDK        "${CMAKE_OSX_SYSROOT}"
  RECIPES    "${recipes_json}"
  IDS        foundation-array-generics-v1
  OUTPUT_DIR "${fresh_dir}")
```

It refuses, before writing anything, a recipe file of another schema, SDK name or SDK archive than
the pinned one; an unknown, repeated or overlapping recipe; a header whose SHA-256 is not the
recipe's; a header or alias that resolves outside the SDK, or an alias that is not the same file; a
replacement whose text does not occur exactly once; and an `OUTPUT_DIR` that exists or resolves into
the SDK. Otherwise `OUTPUT_DIR` appears whole, holding the edited headers and `overlay.json`, a clang
VFS overlay that maps each header's path and its aliases (under the SDK path as given and as
resolved) onto the edited copy; `overlay` is set to its path. Every `old` is found in the SDK's own
text, never in another replacement's output, and two replacements may not overlap. The overlay
matches paths exactly: a spelling it does not list (`Versions/Current/Headers/NSArray.h`, or another
case) reaches the SDK's own header.

A product opts one target in, explicitly:

```cmake
mavericks_target_sdk_metadata(TARGET iTerm2
  SDK        "${CMAKE_OSX_SYSROOT}"
  RECIPES    "${recipes_json}"
  IDS        foundation-array-generics-v1
  OUTPUT_DIR "${CMAKE_BINARY_DIR}/sdk-metadata")
```

That target's Objective-C and Objective-C++ compiles get `-ivfsoverlay <overlay>` beside their
unchanged `-isysroot`; its C and C++ compiles, every other target and every link are untouched. The
overlay lives in a generation under `OUTPUT_DIR` named for its inputs: the SDK path, the recipe
file's bytes, the ids, the Objective-C compilers and this module's own bytes. A reconfigure with the
same inputs reuses the generation once its recipes validate again against the SDK's current bytes
and pin, and every file in it matches the stamp written beside it; a
generation without that stamp, or with a changed, added or missing file, is refused and left as it
is (remove it to regenerate). `SDK` must be the configure's `CMAKE_OSX_SYSROOT`, or the overlay
could never apply.

What it does not do: an overlay changes declarations only, so a recipe can make generic syntax
compile but adds no methods, classes or runtime behaviour, and a binary built with it needs nothing
extra on 10.9. The compiler must read clang VFS overlays (clang22 does); the recipes cover only what
Recaulk ships, and `tests/sdk-metadata-consumer-test.sh` (run by hand on each box, see
`tests/maintainer-tests`) is the evidence for the import orders it checks.

## Build-input host tools

Some build inputs come from tools that run on the build machine, never on 10.9: the pinned
[mulle-xcode-to-cmake](https://github.com/mulle-nat/mulle-xcode-to-cmake) exporter
(`components/mulle-xcode-to-cmake/version`, GPL-3.0, never shipped in a pkg). `MavericksHostTools`
builds them for the host in a configure of their own:

```cmake
include(MavericksHostTools)
mavericks_build_host_tools(tools_bin
  OUTPUT_ROOT "${MAVERICKS_BUILD_ROOT}/host-tools"
  COMPILER    /usr/local/mavergreen/bin/clang-22-cross)   # clang-22 on 10.9
```

On Apple Silicon the tools are arm64, against the pinned 11.3 SDK for macOS 11.0. When CMake itself
runs under Rosetta, the tools' own configure and build are started with `/usr/bin/arch -arm64`, so
neither they nor the tools run translated; if `sysctl` cannot tell but `uname -m` says arm64, it
refuses rather than build x86_64 tools. Elsewhere the tools are x86_64, against the pinned 10.9 SDK
for 10.9. Building them needs `/usr/bin/make`, which is a Command Line Tools stub on every macOS. The
compiler runs with `--no-default-config` and an explicit target, so clang22's product defaults
(Recaulk, its libc++, the 10.9 target) never reach a host link, and links with lld. An x86_64 host
link also passes `-Wl,-U,__availability_version_check`, as clang22's own config does: compiler-rt's
version-check helper names that libSystem function, which 10.9 lacks and never calls.

The tools land in `OUTPUT_ROOT/<key>/bin`, keyed by host arch, compiler, SDK pin, exporter pin and
this module's own files, beside a stamp of each file's SHA-256. The same inputs reuse the entry once
it matches its stamp; an entry that does not (changed, unstamped, or left by an interrupted build) is
set aside as `.rejected-*` and rebuilt, never run. The stamp guards against accidents, not against
someone who can write `OUTPUT_ROOT`: keep it private to the build. One writer builds per key at a time, and an
`OUTPUT_ROOT` inside shipyard or the exporter source is refused. The first build fetches the
exporter's tarball (verified) and the host's pinned SDK.

`MavericksXcodeInputs` uses them to read an upstream Xcode project's source lists without Xcode:

```cmake
include(MavericksXcodeInputs)
mavericks_export_xcode_sources(sources_cmake
  PROJECT       "${src}/iTerm2.xcodeproj"
  TARGETS       iTerm2 iTerm2Shared image_decoder SSKeychain
  PREFIXES      ITERM2 ITERM2_SHARED IMAGE_DECODER SSKEYCHAIN
  HOST_COMPILER /usr/local/mavergreen/bin/clang-22-cross
  OUTPUT_DIR    "${CMAKE_BINARY_DIR}/xcode-inputs")
include("${sources_cmake}")   # ITERM2_SHARED_SOURCES, ITERM2_MODELS, ...
```

`PREFIXES` are the variable prefixes the exporter gives each target, in `TARGETS`' order; with two or
more targets, one it does not use is an error (a lone target's variables take its prefix). The
exporter's `sexport -r` output is read as data, never `include()`d: every line must have the shape it
writes, and every path must be plain (no `[ ] ; $ " \ ( )`, no `..`, nothing absolute) and lead to
something inside the project's directory. Each target's sources, headers and resources are checked, entry
for entry and duplicate for duplicate, against `mavericks-xcode-inputs`, which reads the same build phases through
Foundation's property-list reader and the project's group tree. Only then does the generated file
appear, defining for each prefix:

- `<P>_SOURCES`: the code files its sources phase compiles;
- `<P>_MODELS`: the Core Data models that phase lists, which are not compiled;
- `<P>_NOT_COMPILED`, only when non-empty: other sources that phase lists which the product never
  compiles (only Metal shaders so far), each as `<file type>:<path>`, split at the first colon, such
  as `sourcecode.metal:Shaders/A B.metal`;
- `<P>_PRODUCT_RESOURCES`: other targets' built products its resources phase copies, by product name;
- the exporter's `<P>_INCLUDE_DIRS`, `<P>_*_HEADERS` and `<P>_*RESOURCES`.

Every path is relative to the project's directory, written as a bracket argument. Nothing in the
project runs, and no link, ARC or bundle setting is translated: those belong to the product's own
CMake. The same inputs reuse the export while it matches its stamp; a changed or unstamped export is
refused and left as it is (remove it to export again).

A product that builds on a host the exporter does not (Linux) commits the export instead, and names it
with `COMMITTED <abs file>`; `HOST_COMPILER` and `OUTPUT_DIR` are then needed only to regenerate:

```cmake
mavericks_export_xcode_sources(sources_cmake
  PROJECT   "${src}/iTerm2.xcodeproj"
  TARGETS   iTerm2 iTerm2Shared
  PREFIXES  ITERM2 ITERM2_SHARED
  COMMITTED "${CMAKE_SOURCE_DIR}/cmake/exports/iTerm2.sources.cmake")
```

The committed file is used only while its header matches the prepared project: the SHA-256 of
`project.pbxproj`, `TARGETS` and `PREFIXES` in order, the exporter pin's `DIGEST`, and the SHA-256 of the
body below the header, whose lines and paths must still pass the checks above. Anything else is refused,
naming what differs. To make or refresh it, configure once on a Mac with
`-DMAVERICKS_REGENERATE_XCODE_EXPORT=ON` (and `HOST_COMPILER`, `OUTPUT_DIR`): the export runs and is
written to `COMMITTED` with its header, for committing. A product's macOS job that regenerates and diffs
it, run when the upstream version or the exporter pin moves, keeps it honest.

`MavericksResourceInputs` stages a chosen subset of a pinned zip archive, such as compiled nibs from an
upstream release, without unpacking or running the rest:

```cmake
include(MavericksResourceInputs)
mavericks_extract_resource_members(resources_dir
  ARCHIVE        "${zip}"                       # fetched beforehand, e.g. shipyard_fetch_verified
  SHA256         90e6f2bd3eb2d245f4ab2c9f856c627c8a1536bac024fb3989db417bc3147565
  MANIFEST       "${CMAKE_SOURCE_DIR}/resources/compiled.tsv"
  MEMBER_PREFIX  "iTerm.app/Contents/Resources/"
  VERSION_MEMBER "iTerm.app/Contents/Info.plist"
  EXPECT_VERSION 3.0.15
  OUTPUT_DIR     "${CMAKE_BINARY_DIR}/resources")
```

The manifest's header is `member`, `destination`, `kind`, `bytes`, `sha256` (tab-separated); each line
names a regular file under `MEMBER_PREFIX`, where it goes, `file`, and its exact size and SHA-256.
It uses CMake alone, the same on every host (10.9, a modern Mac, Linux), with no host tools. It checks
the archive's SHA-256 before reading anything, then its listing: each selected member and
`VERSION_MEMBER` must be there exactly once, no two names may match alike (a leading `/` or `./`, a `//`
or `/./` do not make a new name), and no entry may sit under a selected member. That listing check is
what keeps extraction inside its private stage: CMake's extraction writes a matched entry's children
too, through a link it extracted first, so an archive that could do so is refused before anything is
written (`tests/resource-inputs-test.sh` proves it with hostile archives). Only the selected entries
are then extracted, and the stage must hold exactly them, each a regular file of its manifest size and
SHA-256; each is moved to its destination, mode 0644. `VERSION_MEMBER` must say `EXPECT_VERSION` as
both `CFBundleVersion` and `CFBundleShortVersionString`, read with the pinned stevedore; it is never
staged. A Mach-O member (thin or fat) is refused, so upstream code cannot ride in as a resource, and
`MEMBER_PREFIX` must name a directory. Every name, destination, the prefix and `VERSION_MEMBER` are
extraction patterns, so each must be printable ASCII with no glob or list character (`* ? [ ] \ ;`),
no leading `-` or `/`, and no empty, `.` or `..` segment. It also refuses two members with one
destination or one inside another, a missing member, and a damaged, truncated or encrypted archive.
The output appears complete or not at all; any refusal removes the stage.
The same inputs reuse the staged members while each still has its manifest size, SHA-256 and mode and
nothing else is there; anything else is refused and left as it is.

## Conventions for Claude Code

The family's conventions ship as the `mavergreen` Claude Code plugin, from this repo's
marketplace. A product repo's checked-in `.claude/settings.json` registers the marketplace and
enables the plugin, but that alone installs nothing. Install it once, for every family repo:

```sh
claude plugin install mavergreen@mavergreen --scope user
```

then turn on auto-update in `/plugin` → Marketplaces → mavergreen. The plugin carries no
version, so every push to `main` is an update.

### Split clang22

Keep calling `sh "$SHIPYARD_SCRIPTS/fetch_clang22.sh" components/clang22`. A directory with
only `version` keeps the existing behavior through 22.1.8-mavericks.52. Later clang22
releases must publish a `siblings` file in SHA256SUMS. Shipyard verifies it before
fetching the three products. To select an explicit tested set instead, put a single
line in `components/clang22/siblings` with three whitespace-separated release tags in
this order.

```text
CLANG22_VERSION LLVM22_VERSION LIBCXX22_VERSION
```

Copy the exact tested versions from the toolchain producer and update both files together.
The first must equal `version`. All three must have the same 22.x.y upstream. The clang
manifest must require llvm22 and libcxx22 with version floors, and LLVM must require
libcxx22. Each pin must meet the corresponding floors.

A split fetch always uses a private cache under
`MAVERGREEN_CLANG22_CACHE/CLANG22_VERSION/HOST-LLVM22_VERSION-LIBCXX22_VERSION`, with the
usual per-host default cache. It prints the path to `clang22` or `clang22-cross` there.
All three products come from their own checked release assets. Every fetch checks
the release digests, the local tree identity and tool startup. A changed cache or
release fails closed. Investigate the mismatch and retry with a fresh cache directory.
The Linux compiler archive must contain the relative forwarders to its siblings.
On Linux, `install-products.sh` also accepts these forwarders when clang22 declares
version floors for both llvm22 and libcxx22. It resolves those requirements first,
checks the libraries and forwarded tools at their final paths, and links the declared
sdk10-9 before replacing the old compiler. Ordinary product archives must keep
their links inside the product. Run `sh tests/clang22-install-test.sh` to exercise
this path with a local release and disposable installation root.

For private offline use on the same host type, supply an explicit siblings file and run
`sh "$SHIPYARD_SCRIPTS/archive-clang22.sh" components/clang22 local.tar.gz`
with a new output path. Extract into an empty directory with `tar -xzf local.tar.gz`.
Keep the entire `toolchain/` directory together and use its compiler prefix directly.
**Keep this snapshot private.** It includes the configured SDK for offline use.
Published archives continue to use the separate SDK setup flow.

### Linux product archives

For a product that publishes a Linux x86_64 archive, use
`sh "$SHIPYARD_SCRIPTS/fetch_product_tar.sh" SHORT VERSION DEST`.
Pin only the version in the consuming repository. The helper uses the product registry
to find its release, verifies the archive against that release's own `SHA256SUMS`
(fetched afresh each call; an archive it does not list fails), verifies cached downloads and extracted
files, and prints the user-owned prefix on stdout. `--platform macos-x86_64` (or `macos-arm64`,
`macos-universal`) before SHORT fetches the product's macOS standalone archive instead; DEST then holds
the contents of its `SHORT-VERSION/` top directory, which is how a standalone archive bundles a requirement.
VERSION may be given with or without a leading `v`: the release tagged as given is used, and only when
it has no `SHA256SUMS` the other form (drydock tags `v0.13.0`); the asset is always named for the bare
version. `--thin x86_64` (or `arm64`) leaves every Mach-O file of more than one arch in DEST with that
arch alone, through `LIPO` or the pinned clang22's `llvm-lipo`, so a consumer bundles another product's
binary with `fetch_product_tar.sh --platform macos-universal --thin x86_64 SHORT VERSION DEST`. It requires Python 3.9 or newer,
curl, and either shasum or sha256sum. Override `MAVERGREEN_TAR_CACHE` to choose a
local-disk cache; no root installation is required.

A Linux build targeting Mavericks uses `MavericksToolchain.cmake` with explicit
Linux-native clang22 compiler and LLVM tool paths. It selects Darwin and the
configured arch (x86_64 against the pinned 10.9 SDK, arm64 against the pinned 11.3 SDK with
deployment target 11.0) before compiler detection. Use host-native
CMake and build tools. Target executables must be tested on Mavericks, not run as
Linux configure probes. Apple SDK bytes remain separately fetched by `fetch_sdk.sh`.

Linux x86_64 builds can read a disk image without mounting it:

```sh
sh "$SHIPYARD_SCRIPTS/extract_dmg.sh" upstream.dmg extracted-files
```

The destination is the single APFS or HFS filesystem's root. Contained packages retain their bytes;
extracting them is a separate step. The helper fetches the official checksum-pinned 7-Zip release
(`scripts/7zz.pin`), executes only that Linux reader, and publishes the tree after successful extraction.
An absent or empty destination is accepted; populated directories and symlinks are refused. Images
with unresolved partitions, multiple APFS volumes, unsupported filesystems or reader warnings fail
without publishing a partial tree. `fetch_7zz.sh` takes no arguments and prints the verified reader's
absolute path; `SEVENZIP_CACHE` changes its cache directory.

### Linux build images

A product that builds in an Ubuntu container installs an exact package set, by hash, from any source.
Its Docker build context holds `packages.lock` (`name=version` per line, as
`dpkg-query -W -f='${binary:Package}=${Version}\n' | LC_ALL=C sort` prints it), `apt-snapshot` (one
`YYYYMMDDTHHMMSSZ` timestamp of Ubuntu's snapshot archive) and `packages.debs`, which
`sh "$SHIPYARD_SCRIPTS/lock-debs.sh" DIR > DIR/packages.debs` writes inside the base image with
shipyard's scripts mounted: each locked version the base image lacks, with its pool path and the SHA-256
the snapshot's signed index gives it. Before each image build,
`sh "$SHIPYARD_SCRIPTS/stage-apt-debs.sh" DIR` copies in `apt-sources.sh`, `fetch-debs.sh` and the two
TLS roots they trust (do not commit the copies). The Dockerfile then runs, with no `apt-get update`:

```dockerfile
COPY packages.lock packages.debs apt-snapshot isrg-root-x1.pem digicert-global-root-g2.pem \
     apt-sources.sh fetch-debs.sh /tmp/
RUN sh /tmp/apt-sources.sh "$(cat /tmp/apt-snapshot)" /tmp && \
    sh /tmp/fetch-debs.sh "$(cat /tmp/apt-snapshot)" /tmp/packages.debs /tmp/debs && \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends /tmp/debs/*.deb && \
    dpkg-query -W -f='${binary:Package}=${Version}\n' | LC_ALL=C sort > /tmp/actual.lock && \
    diff -u /tmp/packages.lock /tmp/actual.lock && \
    rm -rf /tmp/debs /var/lib/apt/lists/*
```

`fetch-debs.sh` tries the live archive's pool, then Launchpad (which keeps every published .deb), then
the snapshot, in up to three rounds, and keeps only a file with the locked hash: a source that is down
or has dropped a version is skipped. `sh "$SHIPYARD_SCRIPTS/check-apt-debs.sh" DIR`, in the product's
tests, refuses a `packages.debs` that names a version `packages.lock` does not, a Dockerfile that reads
an index, and a staged copy older than shipyard's.

### Guests: other arches

`sh "$SHIPYARD_SCRIPTS/guest.sh" run --os linux --arch riscv64 [--packages "PKG..."] SCRIPT`, or the
`guest` action, runs SCRIPT in a pinned, verified Ubuntu riscv64 image under qemu-user, with the
workspace (yours, and not `/`) bind-mounted at `/ws`. It needs root or `sudo -n`, and a Linux host
with the arch's binfmt entry (`guest.sh setup`). **The guest is the host's root, and the chroot is not
a sandbox**: run in it only what you would run as root yourself. Its packages start no daemon, and
what it made in the workspace is given back to you.

`--os freebsd --arch amd64` (or `arm64`) boots FreeBSD's own pinned VM image under qemu-system instead:
KVM where `/dev/kvm` is yours to write, else TCG. The workspace is copied in at `/ws` and back. Only
regular files and directories come back: a link, a device, a `../` or absolute name, or a name twice
refuses the copy-back, and a file arrives by rename, never written through a hardlink. The run needs no
root and refuses it (only `guest.sh setup`, which installs qemu, takes it). `guest.sh fetch` only
fetches the image, verified.

`--os netbsd` boots NetBSD's own pinned image the same way (amd64's live image through OVMF, arm64's
`arm64.img`), and sets it
up for the run over its serial console: nothing is built or redistributed. `--packages` uses `pkg_add`.
`--os openbsd` installs OpenBSD from its own pinned install image on every run (about two minutes
under KVM; arm64, emulated, about twenty), answering the installer over the serial console.
