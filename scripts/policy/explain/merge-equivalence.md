# merge-equivalence

State: the scoped artifact check verifies an existing candidate against the
published Clang 22.1.8-mavericks.37 native and cross bin trees. The release build
and package lineage still needs a paired producer and corresponding receipts.

Existing or intended home: `scripts/lipo-merge-tree.sh`. Tier: artifact.

In creation mode the shared merge requires a new output path. It treats a dangling link as an
existing entry and leaves that link intact on refusal. Corresponding source
entries must share a file type. A declared content difference can apply to
regular files that differ in bytes.

For every newly created Mach-O file, the merge checks that the output carries
exactly the input architectures. It reads each slice back and compares its
bytes with the corresponding input. The fixture
`tests/policy-lipo-slice-verification-test.sh` rejects same-architecture
replacement bytes and an added architecture despite a successful lipo creation.
It also covers normal object, archive, and fat-input merges. The shared script's
`--verify CANDIDATE` mode checks an existing tree's path and directory sets,
link targets, unchanged data and exact original slice bytes without changing
the candidate.

Run `sh scripts/policy/toolchain-bin-merge.sh CLANG22_PREFIX X86_BIN ARM_BIN
CANDIDATE_BIN` with a trusted LLVM tool prefix, the two extracted released
`bin/` trees, and the existing merged candidate. The rule checks the saved
release input digests and flat directory layouts, compares per-entry modes, and
remeasures all three trees after comparison. The typed result binds the
candidate content and directory digests to those release inputs. Treat
a missing or unrecognized input tree as blocked and a stable divergent
candidate as failed.

The released Clang `22.1.8-mavericks.37` native and cross packages have the same
125 staged `bin/` paths. They contain 24 matching links, 12 equal non-Mach-O
files and 89 corresponding thin Mach-O files. A shared merge requiring x86_64
and arm64 retained all 178 original slices byte for byte. A whole-prefix merge
of those packages refused the different file sets before creating output. The
cross prefix alone has 141 files, including the AArch64 LLVM archives. Two
libc++ paths also differ in type, and 15 corresponding data files differ in
bytes. A merged release must resolve these differences in the paired builds.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-toolchain-one-product-default-target-10-9-x86-64:5 (321–324)

Binding: Finding:  merge-equivalence: build slices independently on Linux, merge require x86_64 and arm64, retain target payload once and reject different non-Mach-O content.

> - **The merge.** Each host slice is built on its own, on Linux, and the slices are merged with
>   `lipo-merge-tree.sh --require-archs "x86_64 arm64"`. Target payload (files that are not host Mach-O,
>   and target libraries already fat) is laid down once; the merge refuses a non-Mach-O file that differs
>   between slices, and that refusal is the proof the payloads agree.

### the-toolchain-one-product-default-target-10-9-x86-64:6 (325–328)

Binding: Finding:  merge-equivalence and merge-cost-recorded: compare installed bin between last pkgs; report backend cost and gate only >6h; build-equivalence compares merged x86_64 to last 10.9-hosted release.

> - **The proofs a merge needs, before it ships:** a diff of the installed `bin/` between the two
>   pkgs of the family's last release; a report of what the AArch64 backend costs the x86_64 slice in build time and size (a
>   report, not a gate, unless it breaks the 6-hour job cap); and `build-equivalence.sh` comparing the
>   merged x86_64 slice with the family's last 10.9-hosted release.

### arm64-is-built-on-linux:2 (1262–1274)

Binding: Finding: arm64-linux: Linux clang22/ld64.lld SDK11.3 floor11.0, named blocker for Mac runner; preset/build_universal/cargo entries; merge requires both arch, equal non-Mach-O and new out; Rust target-scoped variables no global SDKROOT, fail missing aarch64 stdlib (currently unproven); build-root-default for unset root and launcher.

> **An arm64 slice is built on Linux, never on a macOS runner without a named blocker.** Three entries
> produce it; on Linux all use clang22 and `ld64.lld` against the pinned 11.3 SDK at deployment target 11.0 (on a modern Mac the `macos-arm64` preset uses Apple clang):
> the hidden `macos-arm64` preset (a product's preset inherits it as `arm64`, binary directory
> `$env{MAVERICKS_BUILD_ROOT}/${sourceDirName}-arm64`), `scripts/build_universal.sh --source DIR --out DIR
> [--x86_64-preset NAME] [--arm64-preset NAME]` (each arch built with its preset, merged by
> `lipo-merge-tree.sh --require-archs "x86_64 arm64"`; it refuses a non-Mach-O file that differs between
> the arches and an existing `--out`), and `cargo-env.sh --arch arm64` (target-scoped `aarch64_apple_darwin`
> variables, the 11.3 SDK, `MACOSX_DEPLOYMENT_TARGET=11.0`, `CARGO_BUILD_TARGET`, never a global
> `SDKROOT`; it refuses a rust with no `lib/rustlib/aarch64-apple-darwin`). Rust arm64 waits on rust
> shipping the aarch64 standard library: the released pin has none, so that path is unproven end to end.
> A bare `cmake --preset` with `MAVERICKS_BUILD_ROOT` unset fails: as non-root, CMake cannot create
> `/<checkout>-<arch>`; as root, the toolchain refuses after CMake creates it. `shipyard-cmake` is the entry
> point that works everywhere (see "Build OUT of the source tree").

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
