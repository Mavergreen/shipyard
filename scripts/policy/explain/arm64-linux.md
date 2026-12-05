# arm64-linux

State: implemented for the shared Linux arm64 toolchain. Tier: operation.

A Linux configure using the shared arm64 toolchain defaults to pinned clang22
and its ld64.lld, SDK 11.3 and deployment target 11.0. The fixture builds an
actual Mach-O without caller compiler or linker overrides and reads its final
architecture and version fields using the pinned tools. The macOS runner
exception is enforced through `macos-blocker`. The Cargo entry point refuses
the arm64 target when the selected Rust release omits its standard library.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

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

### arm64-is-built-on-linux:5 (1288–1295)

Binding: Finding: NEW verified-tree-cache: fetch scripts stamp pin SHA256 plus tree identity after verification before trusting cache; arm64-linux revisit runner costs, 10.9 AArch64 backend or Linux-only smoke failure; no claim Linux/Mac builds byte-identical.

> **Why:** the family's own toolchain targets arm64 from Linux, so the macOS runner bought only the
> launch, and that is the smoke's job. A scarce runner is spent once per release instead of once per
> build. **What it costs:** a Linux build is not proven to match a Mac build bit for bit; the smoke is the
> backstop. Fetch scripts also stamp a verified unpacked pin (`.mavergreen-tree-verified`, keyed on the pin
> sha256 plus the tree's identity) and trust it afterwards, which took a Linux three-language configure
> from 57-74 s to 3-4 s. **Revisit when** GitHub changes macOS arm64 runner availability or pricing;
> clang22 gains a 10.9-hosted AArch64 backend (the universal toolchain has shipped); or a Linux-built
> arm64 binary fails `modern-smoke` in a way a Mac build would not have.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
