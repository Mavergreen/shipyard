# objc-send-proof

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/assert_binary_compatible.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:29 (229–229)

Binding: Use the shared compatibility guard for floor, recorded SDK and symbols, with Objective-C sends when OBJC_STRICT is requested.

> | `mavericks_assert_binary_compatible` · `MavericksCompatGuard` · `assert_binary_compatible.sh` | proves a built binary is 10.9-safe (floor + recorded SDK + symbol set; with `OBJC_STRICT`, every Objective-C send) | a bespoke compat check |

### the-build-must-also-run-natively-on-10-9:7 (375–382)

Binding: Finding:  no-clt-native/source-tarball-pinned: no git or Xcode stubs absent CLT; pinned source tarballs and clang22 llvm readers. objc-send-proof: strict analyzer fetched/built from verified pins and unavailable prereq fails exit 4, never skip; preserve opt-in and explicit tool overrides.

> - **No git, and none of Xcode's tools, unless the Command Line Tools are installed.** 10.9's own
>   `/usr/bin/git`, `otool`, `lipo`, `nm`, `strings`, `ar`, `libtool`, `ranlib`, `install_name_tool`,
>   `make` and `clang` are stubs that need them (Xcode 6.2's, which takes an Apple ID to download). A
>   native build that must not need them fetches its sources with `fetch_pinned_source.sh`, and reads
>   Mach-O with mavericks-clang-22's `llvm-otool`, `llvm-lipo`, `llvm-nm` and `llvm-strings` (the compat
>   guard takes them as `OTOOL`, `LIPO`, `NM` and `STRINGS`). Opted in (`MAVERGREEN_OBJC_STRICT=1`), the guard's Objective-C analyzer is built on first use with the pinned mavericks-clang-22 package (fetched and verified, never installed) and Drydock's pinned, SHA-256-verified commit tarball, so a guarded native build needs neither git nor the Command Line Tools; a prerequisite it cannot fetch or verify makes the guard fail (exit 4), never skip. The OS itself has `curl` (7.30, TLS that
>   reaches GitHub), `tar` (bsdtar 2.8.3, which reads `.tar.gz` and `.tar.xz`), `patch`, `shasum` and
>   `python` 2.7.

### build-equivalence-a-10-9-build-a-build-elsewhere-core-invariant:5 (489–512)

Binding: Finding:  objc-send-proof: strict opt-in on x86_64 Mac/Linux, pinned analyzer/reference; unsupported/unresolved/cannot-measure fail; bind build evidence to cited file hashes and configured roots, link map/object dirs for undecodable bytes; reject selector overrides when strict and ignored analyzer knobs when off; reviewed objc-api scoped deviation only; flip default after all products measured with grandfathering.

>   - **Objective-C sends are measured, not listed (opt-in until every product is measured).** By default
>     the guard's Objective-C check is a short selector list (`labelColor` and friends): it catches only what
>     it names, and Codex 0.165.0 aborted on 10.9 on a send no list held. A repo opts in with
>     `mavericks_assert_binary_compatible(<target> OBJC_STRICT)`, or `MAVERGREEN_OBJC_STRICT=1` for
>     `assert_binary_compatible.sh`: the guard then runs the strict analyzer (`scripts/objc-compat.sh`, the pinned
>     Drydock's `drydock-objc`) on each binary's x86_64 slice against that release's reference set
>     (`scripts/objc-reference-dir.sh`), on a Mac and on x86_64 Linux alike (Drydock 0.7.0 on; the same binary
>     gets a byte-identical report on either), and any send it finds
>     unsupported or unresolved fails, and one it cannot examine fails as cannot-measure. A binary whose
>     receivers need build evidence (a Rust objc2 binding, an Objective-C provider such as Recaulk's) passes it
>     through `MAVERGREEN_OBJC_BUILD_EVIDENCE`, `MAVERGREEN_OBJC_PROVIDER_PREFIX` and
>     `MAVERGREEN_OBJC_SOURCE_RECEIPT`. Schema-2 evidence keys each review to the files it cites, not to a
>     revision: the build fills its symbols from the artifact with `scripts/objc-resolve.sh`, and the guard hashes
>     the cited files under `MAVERGREEN_OBJC_SOURCE_ROOT` (the prepared tree, whose digest
>     `scripts/objc-build-evidence.sh --tree-digest-only` prints), `MAVERGREEN_OBJC_CRATE_SOURCES` and
>     `MAVERGREEN_OBJC_SDK_ROOT`, so a bump that leaves them unchanged keeps its review. `MAVERGREEN_OBJC_ROOT_KIND=volume` says
>     `MAVERGREEN_OBJC_ROOT` is a staged volume as installed at `/` (default `tree`). Bytes the analyzer cannot decode
>     are read from their objects when `MAVERGREEN_OBJC_LINK_MAP` (the map the evidence names) and
>     `MAVERGREEN_OBJC_OBJECT_DIRS` (colon-separated directories of the placed archives) are set. Opted in,
>     `MAVERICKS_POST_10_9_SELECTORS` and `MAVERICKS_ALLOW_SELECTORS` fail when set (a selector string neither
>     proves a send nor proves a guard), and a guarded send is excused only by a reviewed
>     `- objc-api:<glob>: evidence=<file>#<record id> <reason>` deviation; not opted in, an analyzer knob fails
>     rather than be ignored. The default flips once every family product's binaries have been measured, with
>     today's findings grandfathered (maintainer, 2026-11-07).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
