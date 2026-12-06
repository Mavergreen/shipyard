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

**The CMake product has no HTTPS downloader.** `file(DOWNLOAD https://…)` and HTTPS
`FetchContent` fail with "Unsupported protocol". See [CMake's README](https://github.com/Mavergreen/cmake#readme)
for the limit and the offline FetchContent pattern. Fetch pinned sources with shipyard's
`mavericks_fetch.sh`, `clone_pinned.sh` or `fetch_pinned_source.sh` instead.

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
sudo apt-get install bats cmake python3 jq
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
  HOST_COMPILER  /usr/local/mavergreen/bin/clang-22-cross
  OUTPUT_DIR     "${CMAKE_BINARY_DIR}/resources")
```

The manifest's header is `member`, `destination`, `kind`, `bytes`, `sha256` (tab-separated); each line
names a regular file under `MEMBER_PREFIX`, where it goes, `file`, and its exact size and SHA-256.
`mavericks-resource-extract` checks the archive's SHA-256 before reading any member, reads it with the
system's libarchive, and stages each selected member only after its type, size and SHA-256 hold while
it streams (written mode 0644, never as a link). `VERSION_MEMBER` must say `EXPECT_VERSION` as both
`CFBundleVersion` and `CFBundleShortVersionString`; it is read, not staged. A member that is a Mach-O
file (thin or fat) is refused, so upstream code cannot ride in as a resource, and `MEMBER_PREFIX` must
name a directory. Names are compared in Unicode composed form (a zip made on macOS stores them
decomposed). It refuses an unsafe path (absolute, `.`, `..`, empty segments, or `;`, `[`, `]`, which
CMake would read as syntax), two members with one destination or one inside another, a name
the archive holds twice, a missing member, a damaged, truncated or encrypted archive, and an output
directory that exists or whose parent is a link. The output appears complete or not at all, and
nothing outside it is written. On 10.9, libarchive 2.8.3 reads a zip's symbolic link as a regular file
holding the link's text; such a member is still refused, because its bytes are not the manifest's.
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

### Linux product archives

For a product that publishes a Linux x86_64 archive, use
`sh "$SHIPYARD_SCRIPTS/fetch_product_tar.sh" SHORT VERSION DEST`.
Pin only the version in the consuming repository. The helper uses the product registry
to find its release, verifies the archive against that release's own `SHA256SUMS`
(fetched afresh each call; an archive it does not list fails), verifies cached downloads and extracted
files, and prints the user-owned prefix on stdout. It requires Python 3.9 or newer,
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

### Executable conventions

Run `shipyard-check --root .` after installing shipyard, or
`sh scripts/policy-check.sh --root .` from this checkout. `--list` shows each
contract's migration state; `--explain RULE` reads its rationale. The current
checkout slice checks ingredient presence, untracked and explicitly ignored VERSION,
private local CMake preset overrides when shared presets are tracked,
workflow push triggers that exclude tags,
private working files, scoped compatibility decisions, canonical discovery copies,
Renovate config locations/shared metadata, workflow syntax and release queue identity. Other contracts are explicitly
deferred; continue running the existing family gate and test suites.

The checkout command needs POSIX shell, Git (or a verified snapshot export),
standard host tools and SHA-256, with no credentials or build. `--kind product`
checks a product even when its marker files are missing; `--kind non-product`
explicitly classifies another repository. Unknown classification blocks. Artifact,
runtime checks remain pending tiers requiring built inputs and target evidence.
`shipyard-check --repo-state [--repo OWNER/REPO] --root ROOT` delegates a read-only
configuration audit to an external host `mavergreen-fleet`. Checkout checks run
first; a local failure stops before credential lookup. Completed audit reports
retain both sets of results. It reports the observed
account and source-bound settings; missing or incomplete evidence blocks. Omit
`--repo` only when origin is one literal GitHub URL. An explicit repository
must agree with any recognized checkout origin. This command applies no
repairs and does not prove runtime credentials or complete convention adoption.
Declared vendored trees are excluded from authored-source privacy and patch rules
only after their tracked pin and observed files match `TREE_SHA256` using the
`shipyard-tree/v1` profile (`TREE_FORMAT=shipyard-tree/v1` records that profile).
`sh scripts/policy/tree-digest.sh DIRECTORY` computes it. Missing, changed,
unsupported, ignored or untracked inputs block the exclusion. Older hash formats
remain blocked until a matching verifier is available.

Local compatibility changes use `compatibility-decisions.tsv`: eight tab-separated
fields, `subject`, `sha256`, `kind`, `reason`, `evidence`, `revisit`, `destination`,
`exit-task`. Fields use the policy percent codec for percent/tab/newline/CR.
Kinds are `product-specific`, `shared`, and `temporary-local`; temporary
changes require a destination and exit task. Evidence names an existing source
file. These checks establish scope and evidence presence; they do not certify a
technical argument or a live upstream task. See `--explain local-compat-decision`.

Package original build outputs with
`sh scripts/stage-package-inputs.sh --out NEW_ROOT --copy ORIGINAL_DIR REL_DEST`.
Repeat `--copy` for multiple inputs. The helper refuses AppleDouble contamination
before copying, preserves originals, validates the staged result and publishes a
complete new root. `sh tests/policy-parity-test.sh` runs the same fast semantic
fixtures used in Linux CI and the Mavericks/modern macOS maintainer lists.

Source-to-contract acceptance is separate from structural coverage. The current
source was reviewed clause by clause; its digest-bound acceptance gate is:

```sh
sh scripts/policy/review-inventory.sh --ledger scripts/policy/obligations.tsv \
  --source claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md \
  --reviews scripts/policy/inventory-reviews.tsv --evidence-root .
```

This blocks whenever a source unit or mapping changes without a current review
record and evidence. It verifies those records, not the quality of that judgment.
Inventory acceptance does not prove runtime enforcement or authorize prose
retirement; implementation, host evidence and adoption remain separate states.

### Prepare and verify product sources

Run the shared operation before compilation, with outputs outside the source
checkout:

```sh
sh "$SHIPYARD_SCRIPTS/prepare-product-sources.sh" --root . --inputs sources.tsv \
  --out "$BUILD_ROOT/prepared" --manifest "$BUILD_ROOT/sources.tsv"
shipyard-check --root . --sources "$BUILD_ROOT/prepared"
```

`sources.tsv` has codec-escaped, tab-separated data rows:

```text
source<TAB>upstream<TAB>github-tarball<TAB>pins/upstream.pin
patch-set<TAB>upstream<TAB>patches
```

Registered modes are `github-tarball` (`REPO`, `DIGEST`, `SHA256` key/value pin),
`git` (`REPO`, `REF`, `DIGEST`, using HTTPS or a local file URL), and
`release-archive` (`URL`, `VERSION`, `SHA256`, `TOP`). A release archive is gzip
compressed, fetched over HTTPS or a local file URL, and contains the single real
root directory `TOP`. Its distinct `release-pin` manifest record and generated
provenance identify the URL, release version, archive SHA-256 and expected root;
they do not claim a Git commit. The standalone fetch form is
`fetch_pinned_source.sh --release-archive URL VERSION SHA256 TOP DEST`.
Products with separate tracked version and checksum files can use a seven-field
tab-separated `source` row with name, `release-archive-split`, version path,
checksum path, URL template and root template after the row type.

```tsv
source	sdl3	release-archive-split	UPSTREAM_VERSION	components/sdl/sha256	https://github.com/libsdl-org/SDL/releases/download/release-{version}/SDL3-{version}.tar.gz	SDL3-{version}
```

The parser accepts a three-component numeric version and a lowercase SHA-256.
Use `{version}` in the URL path and archive root. Both pin files are frozen from
the same source snapshot and recorded separately in provenance.

Pins are parsed as data. Shell expressions, custom executable Git transports, TOFU and
unaccounted Git submodules are unsupported. Every snapshot pin candidate
(`components/*/version`, `*.pin`, or `pinned*`) and every `.patch` must be declared
or explicitly excluded by an `exclude<TAB>path` row backed by a current scoped
compatibility decision. Every applied patch needs such a decision too.

Preparation verifies all pins, copies inputs against their snapshot digests,
combines patch sets in declared order with each set in filename order, and calls
the shared no-fuzz patch operation. Changed inputs or a failed producer leave no
published result. A complete manifest and its generated provenance live inside
the new prepared directory; the external manifest is a mirror. Independent
`--sources` checks reobserve the actual trees, current source snapshot and derived
provenance. These checks certify source identity and accounting, not the behavior
or architectural merit of the patches. Existing broader gates remain required.

### Plan test observations

`sh scripts/test-plan.sh --root ROOT --snapshot SNAPSHOT --tier TIER \
--host OS/ARCH --out NEW_PLAN` selects observations from the complete source
snapshot. Tiers are `checkout`, `source`, `artifact`, and `runtime`. The output is
`shipyard-test-plan/v1`: selected observations, named later prerequisites,
blocked observations, uncovered suites, and separately recorded exceptions.
A selection plan is distinct from execution evidence.

Product `test-plan.tsv` rows have six codec-escaped tab-separated fields:
`suite`, `observation`, `capabilities`, `input`, `entry-file`, `args-file`.
Capabilities come from `scripts/policy/capabilities.tsv`; argv files contain one
codec-escaped argument per line and are never evaluated as shell text. Every
top-level shell/Bats suite must be accounted for. A missing Bats installation
blocks selected Bats observations.

Use `fixture:PATH` for a snapshot file, `source:NAME` with `--prepared DIR` for
independently verified prepared sources, and `artifact:NAME` with `--artifacts
FILE` for built files. Artifact bindings use `shipyard-artifact-bindings/v1`, a
`source-snapshot-sha256` identity and `artifact NAME ABSOLUTE_PATH SHA256` records,
followed by the complete record count. The loader verifies actual file bytes.
Portable Mach-O, plist and package readers are tool prerequisites; their use does
not require Darwin. Native observations require an actual compatible process and
hardware architecture, with product floors from `test-target.tsv` rows
`target OS/ARCH MINIMUM_VERSION`. Linux `-` declares no OS-version constraint;
unsupported floor analysis blocks verification. No target is trial-executed.

Configured CTest discovery is supplied through `--ctest-json FILE`, collected in
the configured build phase with `ctest --show-only=json-v1`. The planner reads it
as data and never evaluates product CMake or runs a test. Each configured test is
identified as `ctest:ORDINAL:NAME`; all must have declarations. Disabled or unbuilt
selected commands block readiness. Missing configured discovery remains a named
prerequisite. Duplicate JSON keys, malformed/truncated data and trailing warning
text are errors, even if the producing command returned success.

A legacy `macOS-only` header needs a current capability replacement record in
`test-capability-decisions.tsv`: entry path, entry digest, capability set, reason,
and snapshot evidence path. It cannot silently exclude a portable inspection.
A temporary known host gap can use `test-exemptions.tsv`: suite, entry digest,
source-context digest, exact host, reason, evidence, revisit condition,
destination and stable exit task. `scripts/policy/test-context-digest.sh SNAPSHOT`
computes its context without a self-reference. These records cannot waive
unsupported analysis, missing inputs/tools, or translated execution, and are
reported as `exempt-with-record`, never as executed test proof.

### Execute and verify selected observations

Set `SHIPYARD` to the Shipyard checkout or installed helper root (the directory
containing `scripts/`). From the product root, run a saved selection with:

```sh
sh "$SHIPYARD/scripts/run-repo-tests.sh" --plan "$PLAN" --evidence "$NEW_EVIDENCE"
sh "$SHIPYARD/scripts/test-evidence.sh" verify --root . --plan "$PLAN" \
  --evidence "$NEW_EVIDENCE" --dist "$DIST" --out "$NEW_REPORT"
```

Artifact execution also takes `--artifacts BINDINGS --dist DIST`; prepared source
execution and verification take `--prepared DIR`. Configured CTest execution
takes `--ctest-json FILE --ctest-dir BUILD_DIR`. Unsupported command/property
semantics block before any selected subject runs. In particular, CTest argument
files, `PASS_REGULAR_EXPRESSION` and true `WILL_FAIL` need separate adapters.

The runner captures actual exit statuses and bound logs, then rechecks the source,
plan, helper implementation and supplied artifact bytes/modes. Verification checks
complete selected-subject coverage and classifies the logs again. Required skips,
missing observations and failed processes cannot become passes from printed text.
Runtime plans additionally record the actual OS, OS version, kernel version,
process architecture and hardware architecture. A changed runtime host context
invalidates the plan and its evidence. This operation covers selected observations;
it does not certify an installed application's unselected behavior.

`build-equivalence.sh [--repo ROOT] A B` retains its two-build comparison.
For several build pairs, `--pairs FILE` accepts a complete
`shipyard-equivalence-inputs/v1` frame: `pair ID CODEC_PATH_A CODEC_PATH_B` rows
and an `end COUNT` row. Paths use the policy percent codec; spaces and literal
percent characters are supported. Each pair compares directories or packages
through the same existing interface/mode/byte checks. Deviation usage is combined
across all pairs before unused declarations fail. Batch output prefixes subjects
with `ID/`; positional-mode stdout retains its existing format. Missing inputs or
incomplete/duplicate frames fail before comparisons. This operation does not
certify that the inputs were built from a release plan.
Optional `--observations NEW_FILE` writes a complete
`shipyard-equivalence-observations/v1` sidecar for batch mode, including each
actually completed pair's outcome, aggregate usage and the input-frame digest.
A comparison failure still produces complete observations and exits 1; missing
comparisons or invalid input block with exit 2. Existing output files and outputs
inside comparison directories are refused. These measurements carry
`execution-authority=none`.
`policy/equivalence-result.sh PAIRS OBSERVATIONS STATUS` independently validates
that sidecar against the original frame and captured process status. It returns
0 for a complete passing comparison, 1 for a complete failing comparison, and 2
for missing, inconsistent or incomplete evidence. It reads recorded paths as data;
it does not establish fresh artifact bindings or build provenance.

`policy/equivalence-observation.sh produce --root ROOT --plan RELEASE_PLAN
--left DIST_A --right DIST_B --left-evidence CONFORMANCE_A
--right-evidence CONFORMANCE_B --evidence NEW_DIR` compares every source-planned
package, standalone archive and raw program role. Both distributions need fresh
passing artifact-conformance observations. It freezes the complete distribution
inputs, uses the shared package and validated standalone readers, and invokes the
native batch comparison. A standalone archive requires a uniquely associated
package manifest with the same declared target. An empty comparable set blocks.

The corresponding `verify` operation adds `--out NEW_FILE`. It revalidates both
prerequisites and current inputs, then replays static comparisons through fresh
host readers. Saved execution paths are read only as data; replay uses newly
prepared paths and compares complete outcomes against canonical input bindings.
Exit 0 means all comparable roles pass, 1 means a completed comparison fails, and
2 means evidence is incomplete or stale. These measurements carry no execution
or publication authority, establish no independent-build provenance, and do not
close the separate requirements for other release roles or runtime behavior.

`assert_binary_compatible.sh --observations NEW_FILE BINARY` preserves its default
stdout while recording one completed native measurement. A completed failed
check still writes measurements and exits 1; invalid arguments exit 2 and an
unmeasurable check retains exit 4. The file records actual exception use, rather
than treating a matching filename as evidence that an exception was needed.

`assert_binary_compatible.sh --subjects FRAME [--observations NEW_FILE]` uses the
same guard with a fresh strict Objective-C context for each artifact. Frames use
`shipyard-compatibility-inputs/v1`, `artifact ID CODEC_PATH ARCHS CODEC_SHIPPED_ROOT`
rows, optional `context ID KEY CODEC_VALUE` rows and a final `end COUNT` covering
all artifact and context rows. `ARCHS` is `x86_64`, `arm64`, or `arm64 x86_64`.
Paths retain the native guard's argument spelling for SDK exception matching.
Context keys are `references`, `build-evidence`, `provider-prefix`,
`source-receipt`, `source-root`, `crate-sources`, `sdk-root`, `link-map`,
`object-dirs`, `dsym` and `root-kind`. Their semantics and evidence validation
remain those of the existing strict native guard. Unknown or duplicate fields
block. Batch mode rejects unframed input overrides and selector-list downgrades.

Every native child must acknowledge its actual artifact and source declarations.
SDK and Objective-C exception usage is combined across the complete set before
unused declarations fail. Missing children or malformed completion records block;
a native cannot-measure result stays exit 4. The optional whole-set sidecar is
`shipyard-compatibility-observations/v1`. These are static measurements with
`execution-authority=none`; fresh complete artifact/provider bindings and build,
runtime and publication authority belong to the separate proof adapters.

`policy/compatibility-result.sh FRAME DECLARATION_FACTS OBSERVATIONS STATUS`
independently checks every expected artifact, strict-mode identities, declaration
bindings, unused exception ordinals, aggregates and the captured native exit
status. `DECLARATION_FACTS` is the native deviation adapter output. The consumer
returns 0 for complete success, 1 for complete failure, and 2 for incomplete or
inconsistent metadata. It never opens the artifact/context paths recorded in the
frame. Fresh input proof belongs to the observer.

`pkg_read.sh manifest PKG NEW_FILE` exports the uniquely selected manifest's
original bytes, using the same component and install-location parser as `plist`.
It refuses existing outputs, missing or ambiguous manifests and payload links.
The exported XML can be supplied to standalone validation's `--plist` argument
without reconstructing array values.

`pkg_read.sh volume PKG NEW_DIR` exports every registered component payload into
one installed-volume tree, applying the existing install-location parser. It
preserves ordinary file/directory modes and leaf symlink targets, including paths
with spaces. Conflicting ownership, unsafe or ambiguous names, unsupported modes
and unresolved entity-looking install paths block. The reader freezes inputs,
checks native gzip/cpio completion, and publishes the destination only after
complete membership/type/mode/link and input validation. Existing destinations
are refused. Neither payload programs nor installer scripts are run.

`check-standalone-archive.sh --extract-out NEW_DIR ARCHIVE` exposes the validated
archive top directory for later static comparisons. It validates one private
archive snapshot and publishes the directory after all checks succeed, preserving
file modes. Existing destinations are refused. Equivalence and standalone tree
inspection block with exit 2 on unsupported filesystem entry types, so FIFOs or
devices cannot disappear from their file/link models.

### Observe a planned distribution

`release-plan.sh` remains the pure release decision. Its source root can declare
`release-artifacts.tsv` rows: `ROLE`, `KIND`, `PATH_TEMPLATE`, `TARGET`, separated
by tabs. Kinds are `package`, `standalone`, `feed`, `notes`, `build-info`, `program`
and `data`; literal paths can substitute `{product}` and `{version}`. Targets are
`x86_64`, `arm64`, `universal` or `-`. These are expected subjects, not measured
architecture claims.

```sh
sh "$SHIPYARD/scripts/policy/release-inventory.sh" --root . --plan "$RELEASE_PLAN" --out "$EXPECTED"
sh "$SHIPYARD/scripts/policy/artifact-inventory.sh" --root . --plan "$RELEASE_PLAN" \
  --dist "$DIST" --out "$MEASURED"
sh "$SHIPYARD/scripts/policy/artifact-observation.sh" produce --root . --plan "$RELEASE_PLAN" \
  --dist "$DIST" --evidence "$NEW_ARTIFACT_EVIDENCE"
sh "$SHIPYARD/scripts/policy/artifact-observation.sh" verify --root . --plan "$RELEASE_PLAN" \
  --dist "$DIST" --evidence "$NEW_ARTIFACT_EVIDENCE" --out "$NEW_ARTIFACT_REPORT"
```

Inventory measurement checks complete declared file membership, bytes and modes.
The observation operation runs the existing artifact-facts/conformance operations,
captures producer status before consuming facts, requires typed content coverage,
and binds the selected host reader programs. Verification reobserves the inventory
and reader context, reruns the native fact producer, requires the same complete
facts, and replays conformance. Rewritten fact fields and report hashes cannot
replace fresh measurements.
Source-declared raw Mach-O `program` subjects use the same Mach-O readers as
package/archive payloads. Their observed path and digest must match the measured
inventory; inspection does not execute them. The fact producer's optional
`--programs FILE` argument accepts literal flat basenames, one per line.
Unmeasurable subjects block, including kinds the existing fact producer cannot
inspect. Output files/directories must be new and outside the product source.

Native-program compatibility can be produced and freshly verified after passing
artifact conformance:

```sh
sh "$SHIPYARD/scripts/policy/compatibility-observation.sh" produce --root . --plan "$RELEASE_PLAN" \
  --dist "$DIST" --artifact-evidence "$NEW_ARTIFACT_EVIDENCE" --evidence "$NEW_COMPATIBILITY_EVIDENCE"
sh "$SHIPYARD/scripts/policy/compatibility-observation.sh" verify --root . --plan "$RELEASE_PLAN" \
  --dist "$DIST" --artifact-evidence "$NEW_ARTIFACT_EVIDENCE" --evidence "$NEW_COMPATIBILITY_EVIDENCE" \
  --out "$NEW_COMPATIBILITY_REPORT"
```

This observer derives raw programs and package/archive contents from the source
inventory, freezes the complete distribution, expands packages with the shared
volume reader and archives with validated extraction, and independently reconciles
every native slice against conformance. It runs the complete strict native batch
and binds source, conformance, reader invocations, pinned analyzer and reference
bytes before and after analysis. Referenced exception files must belong
to the source snapshot. Verification replays analysis with freshly prepared paths;
it never executes paths loaded from saved evidence. Complete incompatibility
returns 1; native inability to measure returns 4 without a complete report.
Every outer artifact is inspected too; a native image declared as data or another
nonprogram role blocks rather than disappearing from the subject set. Expected
architectures come from the declared parent artifact. Extracted bytes,
modes and the stable member map are bound and rechecked. Provider/build context
inputs and a zero-program selection require further adapters and currently block
this operation. Unframed ambient context overrides are rejected. The report
identifies its raw-program or packed-program scope.

Run `shipyard-check --root "$ROOT" --dist "$DIST" --release-context "$CONTEXT"`
to run checkout checks, derive the release plan and measure native conformance
and strict compatibility across the complete declared final distribution.
The context repository must match the checkout's literal GitHub origin.
The checker requires the full final inventory for feedback plans as well as
publishing plans.

Add `--runtime "$EVIDENCE"` to verify complete shared runner evidence for tracked
raw program roles on one declared native Darwin target. Use evidence from a runner
you trust. The checker verifies the recorded observations and their bindings to
source, policy and shipped bytes without rerunning the target programs. Package
installation, multiple targets, external prepared sources and CTest runtime
scopes still require separate evidence. The public reports carry
`execution-authority=none`. Keep the existing finalization and publisher gates.

The portable workflow model is available through
`sh scripts/policy/workflow/model.sh read FILE --revision REVISION --out NEW_MODEL`.
It emits complete `shipyard-structured/v1` typed paths with original line numbers,
source bytes digest and optional caller-supplied Git revision. Unsupported YAML
fails with a source location; it never publishes a partial model. The supported
workflow subset and immutable public corpus are documented in
`tests/fixtures/policy/workflows/README.txt`. No Python is needed by this reader.

`model.sh applicable --model MODEL --event EVENT --ref REF` emits
`shipyard-workflow-applicability/v1` with `yes`, `no` or `cannot-verify`; the latter
exits 2. Supply `--base-ref refs/heads/BRANCH` for pull requests,
`--paths FILE` for path filters (literal repository-relative changed paths, one
per line), and `--default-ref REF` for default-branch events such as schedules.
Dispatch declaration does not imply push applicability. A query binds the source
revision/digest and supplied path digest. Missing event activity or unsupported
context blocks verification. Applicability describes configured trigger filters;
it does not prove that a run or any required check succeeded. Fleet must use
current trigger applicability before selecting historical main runs, and missing
check evidence must never become proven green.

For host parity, run `sh scripts/verify-policy-host.sh --profile enforcement --out NEW.tsv`
from a clean committed checkout. Its `policy-host-enforcement/v2` profile discovers the
tracked policy, test-planner and test-evidence shell suites and their source/native-gate dependencies.
The report binds the commit, tree, policy code and host identities; each selected suite
must pass the shared process/log classifier and finish with its PASS marker. Empty coverage, missing tools and code changes during
the run block the report. This profile supplements the full repository test runner.

Workflow expression and scenario operations also use this native model.
`policy/workflow/expressions.sh --expression FILE --context JSON --out NEW`
returns a typed value bound to both input digests. `--inspect` replaces context
loading with AST reference inspection and emits no credential values. Unknown
functions or missing value producers block evaluation.

`model.sh evaluate --model MODEL --contexts JSON --scope SCOPE --out NEW`
currently supports `job-conditions`, `steps`, `signing-key-isolation`, and
`workflow-contracts`. Scenarios provide explicit potential job/step outcomes,
producer outputs, cancellation and typed expression contexts. Step scope keeps
outcome separate from conclusion and applies implicit success gating. These are
scenario simulations; they are not evidence that a product test executed, nor
proof that the supplied scenarios cover every possible event and producer.

The `workflow-contracts` scope additionally takes `--root ROOT --snapshot FILE
--contracts ROOT_REL_FILE`. Its versioned operation classifications must cover
every executable step, match the actual reparsed workflow and have a current
source-bound decision with tracked evidence. Classifications retain reviewed
status; their semantic honesty and actual behavior remain distinct questions.
The scope checks publication eligibility, successful ordered proofs, fresh builds,
a later non-skipped scan after each signing attempt, publishing-only smoke and concurrency
identity preservation in each supplied scenario. Unsupported identity-dependent
comparisons and unresolved reusable producers block instead of becoming passes.
The dedicated `model.sh concurrency --model MODEL --out NEW` query proves queue
identity separately from job execution. It covers the declared event set plus the
family PR/push/dispatch contract using symbolic refs and run IDs. Unknown queue
values, computed property access, unsupported numeric identity arrangements and
open reusable callers block inspection. `--catalog` emits the source/model-bound
expected cases; an independent consumer rejects missing cases, stale bindings and
process/verdict mismatches. The default source checker applies this query to release
workflow YAML. Parser models must match the actual frozen source path, bytes and
format before either syntax or queue proof can pass.
Other workflow contracts remain planned until complete trusted producer coverage,
scenario generation and adoption have been demonstrated.

`model.sh closure --root ROOT --snapshot FILE --entry WORKFLOW --out NEW_DIR`
freezes reachable local reusable workflow sources and models into an atomic
closure outside the source root. Callees must declare `workflow_call`; cycles
and malformed source prevent publication. Model identities use stable logical
source paths and the snapshot digest. A remote call without a trusted producer
contract produces a complete manifest with a named gap and exits 2; it neither
fetches that caller nor silently accepts its URL as proof.

`model.sh call-inputs --root ROOT --snapshot FILE --entry WORKFLOW --closure DIR
--out NEW` checks recursive input signatures/defaults and literal or input-bound
expression types. `model.sh permissions` takes the same source arguments and an
optional `--defaults JSON`; it models requested permission ceilings per call
instance. Unknown defaults, scopes and origin-sensitive OIDC flows block.
These requested permissions do not establish actual token authority.

`model.sh graph --root ROOT --snapshot FILE --entry WORKFLOW --closure DIR
--contexts JSON --out NEW` simulates local reusable job conditions and declared
outputs. Each case supplies `name`, `context`, `cancelled`, and a complete flat
`outcomes` map keyed by instance/job, such as `root/build`, `root/call`, and
`root/call/test`. Inputs use the same signature/binding implementation as
`call-inputs`. The graph checks caller result consistency, isolates repeated
calls, preserves implicit status gating, and keeps skipped caller outputs empty.
A supplied all-skipped engine result is recorded as an explicit assumption.
With `--scope steps`, each case also supplies complete `step_outcomes` lists
keyed by leaf instance/job and a `step_outputs` map keyed by instance/job, step
ID and output name. The shared step engine models implicit status conditions,
`always()`, cancellation and continue-on-error. Source-declared job outputs may
consume those step values; every supplied output is an explicit assumption row.
Missing output facts remain unavailable when consumed. Source bodies are never
executed. `--scope signing-key-isolation` additionally checks eligible PR fields
and named reusable caller secret bindings for signing-key requests; bulk secret
inheritance requires a secret-flow adapter and blocks this scope.

Matrices, unsupported engine-result cases and remote producers require adapters;
consuming an unavailable failed output blocks. These scopes remain simulations
with supplied result facts, separate from execution evidence, full secret and
permission flow, trusted producer contracts and complete scenario coverage.

`graph --scope workflow-contracts --contracts INDEX` applies the shared
publication and proof-ordering predicates across local reusable calls. INDEX is
a source-tracked JSON map from each workflow containing executable steps to its
reviewed operation-contract file. Every leaf step must be classified; missing,
stale or unrelated records block. Caller entry and completion dependencies connect
callee proofs to downstream publication. A local call is accepted by the binding
reader only with a freshly rederived canonical closure. The report binds all
operation bindings. These reviewed roles constrain simulated eligibility and
ordering; they remain separate from actual execution and trusted remote producers.

The pure `policy/remote.sh check-coverage` verb accepts a strict JSON observation
with `head_sha`, `complete`, `required`, `checks` and latest-per-context `statuses`.
Every required `{name, app_id}` needs successful evidence on that head; a positive
App ID binds the producer identity, while null allows any producer. Skipped,
neutral, pending, missing and wrong-head or wrong-App results cannot satisfy a
requirement. The framed result binds the exact input SHA-256. Incomplete input,
unknown fields and an unavailable requirement set block verification. This checks
observed context coverage; it does not certify the check producer's behavior.

The checkout command now enforces `workflow-duplicate-keys` with the shared native
reader for tracked and untracked workflow files. Duplicate keys, unsupported YAML,
links and changed inputs block; absent workflows are explicitly not applicable.
The Linux CI/release host workflow runs that same checkout command on its own
source. The discoverable `policy-self-check` suite also checks Shipyard’s actual
checkout through the shared local/CI test runner, alongside the retained
conventions gate and semantic parity fixtures.
Other planned contracts remain listed as deferred; this is partial adoption.

`model.sh producer --contract required-gate/v1 --root ROOT --snapshot FILE
--out NEW` verifies the local native gate action and all eight helper/parser
files against the installed versioned source catalog. It executes no product
code. Recursive step scopes bind this contract for the local required-gate action
and use the runtime's shared result predicate. The expression reader verifies
that its input directly serializes the complete actual `needs` object; fabricated
or transformed inputs block. A supplied successful result contradicting that
predicate blocks. Passing the predicate is a necessary condition for success;
execution can still fail. This source contract does not establish actual runtime
success, complete gate dependencies, remote action identity or token authority.

`sh scripts/lifecycle-preflight.sh --operation push --root ROOT --proposal FILE
--observed FILE --out NEW_REPORT` checks source and observation bindings before
host review. `release` uses the same interface. Proposals bind the operation,
repository name and numeric ID, ref, base and proposed commits, source snapshot,
and mutation scope. Original Git tree contents, symlink bytes and executable
kinds are compared with the actual snapshot; index hints cannot hide an edit.
Observations bind the same repository and target ref, remote
base commit, sampling time, and explicit collection coverage for issues, pull
requests and runs. Both inputs use versioned, completed data frames; unknown
fields, stale observations and changed source fail verification. If the checkout
has an origin URL configured, preflight requires one literal GitHub origin that
matches the proposed repository and rechecks its identity before publishing
the report. Offline checkouts without an origin remain valid inputs.

Fleet's `preflight --operation push --repo OWNER/NAME --root ROOT` obtains
fresh repository identity, remote base, open issues, pull requests and active
runs. The trusted native `policy/remote.sh lifecycle-plan` adapter derives the
proposed commit and snapshot from the actual checkout, prepares the closed
proposal and invokes the same preflight. It accepts no saved approval. Fleet
preserves blocked reports and checks their observation digest, operation,
completion and absence of execution authority. Unreadable or changing provider
collections yield no partial plan. This command does not execute the proposed
operation; operation-specific review and authorization remain separate.

The report enumerates open work and active runs. Only Renovate's issue titled
Dependency Dashboard is excluded; Renovate pull requests remain visible. Missing
collection access cannot establish an empty work list or run queue. The run
observation covers all active runs. API `head_branch` association labels use
`run-head` records and remain distinct from full-ref `run` records; neither
authenticates publication eligibility. Main-queue counts are separate.
Release proposals and main workflow changes with an active run require its
verified publication classification. A local `approved` field cannot satisfy a
review or permission boundary.

Release observations additionally declare complete release history. An existing
release exempts the first-only README check. With no releases, the preflight
runs the shared `check-readme-reviewed.sh` on the proposed commit's frozen README;
a missing README or retained marker fails, and unavailable history or linked
source blocks. Unrelated Git tags do not satisfy release history. This marker
check does not measure human authorship. Fleet collects this extra history only
for release readiness, using the same stable repository and ref observation.

Reports bind the captured inputs and trusted helper bytes and carry
`execution-authority=none`. Success means the covered observations are ready for
host review, with execution, authenticated approval and operation-specific proofs
still owned by their supported operation. Setup and review require their further
scoped context adapters. This pure command performs no GitHub writes or product
hook execution. The shared host profile includes its fixtures, including the
installed helper and parser dependency checks.


The native scaffold initializer accepts
`sh scripts/shipyard-scaffold.sh KIND SHORT --out NEW_DIR --facts FILE`, with
`outside-upstream`, `own-upstream` or `no-pkg`. Its closed generator input is:

```text
schema	shipyard-scaffold-facts/v1
identity	product	Widget
identity	versioning	port
identity	upstream-version	1.2.3
identity	release-model	auto-cut
end	4
```

The versioning field uses the existing five schemes. Auto-cut currently requires
`port`; other schemes use `deliberate`. The initializer writes canonical ignore,
Renovate, comment-reason and discovery files, an owned parameter manifest and a
thin caller of the shared release planner. README, ingredient, upstream-version
and build-recipe seeds remain editable. `--check DIR` compares owned bytes and
modes without executing or replacing those seeds. An existing destination is
refused.

The generated `build/release-plan.sh --context FILE --out NEW_PLAN` uses the
installed shared planner through canonical discovery. Generation and checks
report `scope=initialization`, `execution-authority=none` and incomplete adoption.
Release orchestration, upstream verification, product build/proof recipes,
registry/setup and review still need their required integrations. No-pkg keeps
these requirements; it does not automatically mean a notes-only release.
