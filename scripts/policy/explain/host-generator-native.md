# host-generator-native

State: implemented in the shared `cargo-env.sh --host-build` operation.
It validates the Rust compiler's native target, clears inherited package target,
SDK and compiler overrides, then invokes its Cargo with a locked release build
for the native tuple. The requested generator and output directory stay with
the caller. Apple Silicon needs an explicit native Rust prefix. Linux x86_64
requires its host C compiler.

Existing or intended home: `scripts/cargo-env.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-rust-product-builds-on-linux:4 (1213–1219)

Binding: Finding: cargo-env-targeted/host-generator-native: cargo --release --locked Darwin target, separate Linux host build for executing generators; target-specific CC/CXX/AR/RANLIB, no global RUSTFLAGS/CC/CXX; do not install products: rust when archive lacks manifest.

> `build.sh` runs `"$CARGO" build --release --locked`: `CARGO_BUILD_TARGET` is `x86_64-apple-darwin`, so
> the binary lands in `$CARGO_TARGET_DIR/x86_64-apple-darwin/release/`. Anything that must **run** at
> build time (man pages, completions) comes from a second, host build with
> `--target x86_64-unknown-linux-gnu`, as Apple Silicon already does. No product sets `RUSTFLAGS`,
> `CC` or `CXX`: the target-specific `CC_x86_64_apple_darwin`, `CXX_…`, `AR_…` and `RANLIB_…` keep the
> host's build scripts and proc macros on the host's `cc`. Never pass `products: rust@…` to install@v1
> for this: the rust archive carries no manifest, so it fetches the 200 MB pkg only to read one.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
