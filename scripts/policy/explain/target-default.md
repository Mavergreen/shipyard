# target-default

State: implemented for the supported installed driver entry points on native Mavericks.

Run `sh scripts/policy/native-toolchain-default.sh INSTALLED_PRODUCT_PREFIX
NEW_REPORT` on Mavericks to compile, link and run the default target probe.
The supported entry points are Clang C and C++, Go 1.26 and 1.27 with cgo,
Rust, and Swift. The adapter checks the installed product identity and records
driver and output hashes. It runs only a verified x86_64 executable stamped
for deployment 10.9 and SDK 10.9. Compiler caches and output stay in scratch.

On Mavericks 10.9.5, the published Clang `22.1.8-mavericks.37` native C and
C++ drivers, installed Go `1.26.11-mavericks.32` and `1.27.4-mavericks.31`,
Rust `1.99.1-mavericks.23`, and Swift `6.4.2-mavericks.5` each linked an x86_64
program stamped for deployment 10.9 and SDK 10.9 with no target option. All six
programs ran on the same host. The Go programs used the shipped default cgo
compiler. Swift selected its materialized 10.9 SDK view and used a scratch
module cache. The installed arm64 Go `1.26.10-mavericks.1` cross package also
declares `GOOS=darwin` and `GOARCH=amd64` in `go.env`. Native execution of
that driver and the remaining host and language entry points need their own
measurements.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-toolchain-one-product-default-target-10-9-x86-64:2 (302–306)

Binding: Finding:  target-default: every host/entry point defaults 10.9 x86_64, explicit target for host; NEW target-default-triple-agrees: built-in triple matches cfg even without default config; revisit modern-Mac main consumer.

> **With no target named, every host slice and every entry point yields 10.9 x86_64; building for the
> host needs an explicit target.** Entry points are the cfgs, the built-in default triple, go.env, rust's
> default target and swift's default, on Linux, a modern Mac and 10.9 alike. The built-in triple matches
> the cfgs, so `--no-default-config` changes nothing about the target. **Revisit when** a family
> consumer's main product is a modern-Mac binary.

### build-out-of-the-source-tree-onto-fast-local-storage:11 (420–422)

Binding: Finding:  target-default/preset-root-derived: shared preset target semantics; consumer x86_64/arm64 inherits shared names without binaryDir or root. NEW consumer-preset-inheritance if no exact contract.

>   `mavericks-x86_64` is 10.9 x86_64 on any host; `macos-arm64` is 11.0 arm64 on Linux or a modern
>   Mac. A consumer's presets are named `x86_64` and `arm64`, supply neither `MAVERICKS_BUILD_ROOT` nor
>   `binaryDir`, and just inherit:

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
