# cxxabi-single

State: implemented for selected static Mach-O archives before linking.

Implementation: `scripts/policy/prebuilt-cxxabi.sh ARCHIVE EXPECTED_SHA256`.
Tier: artifact. This operation freezes the selected bytes, runs the shared
native guard, and records a complete typed result bound to the supplied hash.
Its scope covers the named prelink input. Product workflows select those
inputs and packaged dynamic references use artifact conformance.

For absolute Mach-O load commands, artifact conformance recognizes the
registered libcxx22 install name
`/usr/local/mavergreen/libcxx22/lib/libc++abi.1.dylib` and the system runtime.
The compiled fixture also loads a runtime with the same basename and a
`libcxx22` parent from a private vendor path, which is reported. The installed
package reader also resolves a loader-relative reference when the target file
is a readable dylib with the importing architecture in the measured package.
A text file or an image for another architecture cannot establish a selected
runtime. The check retains canonical system and family runtime aliases. For an executable
directly importing `@executable_path/.../libc++abi.1.dylib`, the reader can
prove a same-slice dylib at the resolved package-contained path. For
`@rpath/libc++abi.1.dylib`, it can prove the same in the first run-path entry
of the measured package. An earlier unresolved entry withholds a selected
runtime finding. Later run paths, inherited loader chains, external
dependencies, relocatable archives, and complete prelink producer coverage
remain open.

To inspect a prebuilt static Mach-O archive before linking, run
`scripts/check-prebuilt-cxxabi.sh ARCHIVE`. It reads a regular archive or
its gzip-compressed form with the same symbol reader as artifact conformance.
Visible and hidden runtime definitions both fail. An incomplete Mach-O
measurement, including a bitcode member, blocks. A clean input reports its
SHA-256 so the build can identify the exact checked archive.

The pinned Codex x86_64 V8 150.4.0 input
(`e0d9bb64e8b3a034c2930c83972f3f35760211148342fa0407b38250ef330856`)
failed for hidden `___cxa_throw` and `___gxx_personality_v0` definitions.
The archive produced by the tracked Codex stripping step passed after it
removed the 16 runtime members. The clean archive SHA-256 was
`662c371b14d331d2a6432c027a2a87f11a94b0d9c8723adf241f98e53b774112`.
[Published V8 inputs](https://github.com/openai/codex/releases/tag/rusty-v8-v150.4.0)

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### sdk-pinning-checked-on-what-ships:20 (2438–2447)

Binding: Finding: cxxabi-single: inspect prebuilt C++ archives llvm-nm for runtime definitions, strip/rebuild or scoped reason+exit; artifact checker covers shipped binaries but stripped/fetched binaries can escape, so prelink check matters.

> **A vendor's prebuilt C++ archive may carry its own C++ runtime.** The family allows one libc++abi per
> process, the system's. Before linking a prebuilt `.a` that holds C++ (rusty_v8's V8, say), check it
> with `llvm-nm` for `___cxa_throw` or `___gxx_personality_v0`. If it defines either, do one of three
> things: strip those members from the archive, rebuild it against the family runtime, or declare
> `- cxxabi:<path>: <reason>; exit: <how it goes away>`. The link will not tell you: codex-cli shipped
> two runtimes in 0.161.0-mavericks.1, and the only signal was an accidental duplicate symbol against
> Recaulk, which clang-22 22.1.8-mavericks.12 removed by linking Recaulk last. Artifact conformance's
> `cxxabi` check ("One C++ runtime per process", under "Artifact conformance") catches such a binary
> in a pkg it reads, unless the binary is stripped. It does not read a binary fetched from another
> release at build time, which is how codex-cli's two-runtime `codex-code-mode-host` arrives.

### artifact-conformance-checked-at-package-time:10 (2595–2595)

Binding: Finding:  version-scheme/identifier/bundle-id/launchd-label/install-path/manifest/base/sdk-pin/cxxabi-single: enforce declared version shape, family identifiers/layout/base order, archive floor10.9.5, pinned per-slice SDK and single C++ runtime; split into atomic contracts.

> | Siblings | the version has the shape of the scheme `## Versioning` declares (`<upstream>-mavericks.N` with none; see "Versioning"); pkg identifier, top-level bundle identifiers and launchd Labels under `dev.mavergreen.*`; installed files only where the family installs, with a manifest and the base component first (see "Install layout and identity", below); a product archive declares the 10.9.5 floor; every shipped Mach-O slice records its arch's pinned SDK (see "SDK pinning"); no shipped Mach-O carries or loads a second C++ runtime (below) |

### artifact-conformance-checked-at-package-time:22 (2670–2678)

Binding: Finding:  cxxabi-single: scan every shipped Mach-O including archive members except non-Mach-O, fail defined C++ runtime machinery (visible or hidden) beyond allowlist or loaded non-system/non-libcxx22 runtime, once per path.

> **One C++ runtime per process (`cxxabi`).** Two copies of libc++abi in one process each keep their own
> exception and type-info state, so a throw that passes from one to the other is not caught, or
> terminates. `artifact-facts.sh` reads every shipped Mach-O, archives member by member (a member that is not Mach-O, such as an rlib's `lib.rmeta`, is skipped), with
> `macho-cxxabi.sh`, and emits two facts: `cxxabi-defines <artifact> <path> <arch> <symbol>
> <visible|hidden>` for each C++ runtime symbol (`scripts/cxxabi-machinery.txt`) a slice defines beyond the
> allow-list, and `cxxabi-loads <artifact> <path> <arch> <load path>` for each libc++abi it loads other
> than `/usr/lib/libc++abi.dylib` or libcxx22's `libc++abi.1.dylib`. Conformance fails either, once per
> path. Hidden definitions count: codex-cli's `bin/codex-code-mode-host` carried a whole libc++abi as
> private externals, and it is still a second runtime.

### artifact-conformance-checked-at-package-time:23 (2680–2685)

Binding: Finding:  cxxabi-single: allowlist derives pinned Recaulk archive, fetch only when definitions found; pointer-catch vtables allowed hidden only, visible only libcxx22 runtime by declaration.

> - **The allow-list is what the pinned Recaulk defines.** `cxxabi-allowlist.sh` reads `lib/librecaulk.a`
>   of the release `scripts/recaulk.pin` names (Renovate bumps it), so a back-fill Recaulk adds is allowed
>   the day the pin moves. It is fetched only when a slice defines machinery. The two pointer-catch
>   vtables (`__ZTVN10__cxxabiv119__pointer_type_infoE`, `__ZTVN10__cxxabiv129__pointer_to_member_type_infoE`)
>   are allowed only hidden, as `librecaulk.a` links them; a visible one is a runtime's, which only libcxx22's
>   `libc++abi.1.dylib` may define, by declaration.

### artifact-conformance-checked-at-package-time:24 (2686–2687)

Binding: Finding:  compat-exception-scoped/cxxabi-single: deliberate second runtime requires installed-path scoped cxxabi glob reason and exit.

> - **A deliberate copy is declared**, scoped to the installed path:
>   `- cxxabi:<glob>: <reason>; exit: <how it goes away>`. The failure message prints the line to add.

### artifact-conformance-checked-at-package-time:25 (2688–2691)

Binding: Finding:  legacy-grandfather-burndown/cxxabi-single: registered repo/path including %20 spaces warns; remove line after linking libcxx22 or declaring copy.

> - **Grandfathered paths warn.** A `cxxabi <repo> <path>` line in `scripts/conventions-grandfathered`
>   (the path as the facts spell it, spaces as `%20`) turns that path's failure into a `::warning::` for
>   that repo, known from `$GITHUB_REPOSITORY` (see "Grandfathered findings", below). Linking libcxx22, or
>   declaring the copy, retires the line.

### artifact-conformance-checked-at-package-time:26 (2692–2694)

Binding: Finding:  cxxabi-single: revisit visible Recaulk pointer vtables or need runtime exception not expressible per path.

> - **Revisit** if Recaulk starts exporting the pointer-catch vtables visibly from the programs it links
>   (each such program then fails until declared), or if a product needs a second runtime that no
>   path-scoped declaration can describe.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
