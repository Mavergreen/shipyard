# rust-linux

State: implemented for the pinned 10.9 cross-build environment on Linux x86_64.
The shared operation checks the host and its C compiler before it resolves Rust,
clang22 and the SDK and emits Cargo's Darwin target environment. Rust selection
continues to prefer a matching installed pin and otherwise verifies the Linux
release archive in the user cache. Package symbols and launch evidence belong
to the artifact and runtime checks.

Existing or intended home: `scripts/cargo-env.sh`. Tier: operation.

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

### a-rust-product-builds-on-linux:3 (1194–1211)

Binding: Finding: EXAMPLE Rust CI YAML illustrates :2 plus history-complete, shipyard-install, build-outside-source and package gates; specific runner timeout is example unless separately required.

> ```yaml
>   build:
>     runs-on: ubuntu-latest
>     timeout-minutes: 60
>     steps:
>       - uses: actions/checkout@v7
>         with: { fetch-depth: 0, persist-credentials: false }
>       - uses: Mavergreen/shipyard/.github/actions/install@v1
>       - name: Build out of tree
>         run: echo "MAVERICKS_BUILD_ROOT=$RUNNER_TEMP/mm-build" >> "$GITHUB_ENV"
>       - name: The 10.9 cargo environment (pinned rust, clang22, SDK)
>         run: sh "$SHIPYARD_SCRIPTS/cargo-env.sh" components/rust >> "$GITHUB_ENV"
>       - name: Build and gate
>         run: sh build/build.sh
>       - name: Package
>         run: sh build/package.sh
>       # ... tests, notes, feed, artifact conformance and upload, unchanged ...
> ```

### a-rust-product-builds-on-linux:17 (1252–1258)

Binding: Finding: rust-linux: record non-byte-identical Linux/Mac dylib differences, not unsupported bitwise equivalence; revisit archive manifest or crate requiring Mac.

> **Why:** the rust release ships a Linux-hosted toolchain that targets 10.9, so a Rust product's
> macOS runner bought nothing a Linux one cannot do. ripgrep 16.0.0 built this way passes the compat
> guard and artifact conformance and runs on 10.9.5 (2026-11-24). **What it costs:** the Linux binary
> loads only the dylibs it uses (`clang.cfg` passes `-dead_strip_dylibs`), where the macOS-built one
> also loaded CoreFoundation, Security and the rest, so the two builds are not byte-for-byte alike.
> **Revisit when** the rust release's Linux archive carries its manifest (install@v1's `products:`
> becomes the cheaper path), or a crate's build script needs a Mac at build time.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
