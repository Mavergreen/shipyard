# cargo-env-targeted

State: implemented in the Cargo target environment operation.

The shared producer selects the Darwin target, toolchain and SDK before it prints
any variables. Compiler and linker overrides are target-scoped. On arm64 it
requires the target standard library, the selected Clang distribution's linker,
and the selected SDK's libc++ headers. The fixture covers both architectures and
both CI environment-file and shell export formats.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-rust-product-builds-on-linux:2 (1186–1192)

Binding: Finding: rust-linux/cargo-env-targeted: cargo-env selects pinned Rust, clang22, SDK10.9; installed matching Rust else verified archive in user cache; rustc wrapper sets floor/isysroot and clang cfg links Recaulk. Preserve resulting defined symbols as evidence, not indiscriminate global requirement.

> **A Rust product's 10.9 binary is built by cargo on `ubuntu-latest`, with the environment
> `cargo-env.sh` prints.** It names the pinned Mavergreen/rust (`fetch_rust.sh components/rust`: an
> installed `/usr/local/mavergreen/rust` at the pin, else the release's `rust-<pin>-linux-x86_64.tar.gz`,
> verified and unpacked into `~/.cache/mavergreen-rust`, no root needed), shipyard's pinned clang22
> (`fetch_clang22.sh`) and the 10.9 SDK (`fetch_sdk.sh`). On Linux the rust's `rustc` wrapper adds the
> 10.9 floor and hands `SDKROOT` to the link as `-isysroot`; clang22's `clang.cfg` links Recaulk, so the binary
> defines `_clock_gettime` and `_CCRandomGenerateBytes` itself. The build job:

### a-rust-product-builds-on-linux:4 (1213–1219)

Binding: Finding: cargo-env-targeted/host-generator-native: cargo --release --locked Darwin target, separate Linux host build for executing generators; target-specific CC/CXX/AR/RANLIB, no global RUSTFLAGS/CC/CXX; do not install products: rust when archive lacks manifest.

> `build.sh` runs `"$CARGO" build --release --locked`: `CARGO_BUILD_TARGET` is `x86_64-apple-darwin`, so
> the binary lands in `$CARGO_TARGET_DIR/x86_64-apple-darwin/release/`. Anything that must **run** at
> build time (man pages, completions) comes from a second, host build with
> `--target x86_64-unknown-linux-gnu`, as Apple Silicon already does. No product sets `RUSTFLAGS`,
> `CC` or `CXX`: the target-specific `CC_x86_64_apple_darwin`, `CXX_…`, `AR_…` and `RANLIB_…` keep the
> host's build scripts and proc macros on the host's `cc`. Never pass `products: rust@…` to install@v1
> for this: the rust archive carries no manifest, so it fetches the 200 MB pkg only to read one.

### a-rust-product-builds-on-linux:9 (1225–1225)

Binding: Finding: cargo-env-targeted/portable-readers: clang22 llvm Mach-O tool overrides on Linux instead of native Mac binaries.

> | `otool`, `lipo`, `nm`, `ar`, `strip`, `install_name_tool` | `$OTOOL`, `$LIPO`, `$NM`, `$AR`, `$STRIP`, `$INSTALL_NAME_TOOL` (clang22's `llvm-*`, which `cargo-env.sh` sets) |

### a-rust-product-builds-on-linux:16 (1247–1250)

Binding: Finding: portable-readers: off Mac Mach-O readers default clang22 llvm tools, never GNU ar/nm; cargo-env-targeted: arm64 entry waits on aarch64 Rust stdlib.

> Off macOS, shipyard's own Mach-O readers default to clang22's `llvm-*` even with none of those
> variables set, and never to the host's GNU `ar` or `nm`, which cannot read Mach-O and mangle Darwin
> archives whose members share a name. `cargo-env.sh --arch arm64` is the arm64 entry point ("arm64 is
> built on Linux", below); it waits on rust shipping the aarch64 standard library.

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
