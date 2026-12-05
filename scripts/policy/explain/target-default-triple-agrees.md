# target-default-triple-agrees

State: planned; no executable enforcement is claimed.

Contract: The built-in compiler target triple agrees with the default cfg even when default config is disabled; revisit when a modern-Mac product becomes the main consumer.

Intended home: `scripts/assert_binary_compatible.sh`.

Clang 22.1.8-mavericks.37 on Linux resolves the configured target to
`x86_64-apple-macosx10.9.0` and the target with `--no-default-config` to
`x86_64-unknown-linux-gnu`. On native Mavericks both modes resolve to
`x86_64-apple-macosx10.9.0` and emit x86_64 Mach-O objects for 10.9. The Linux
bootstrap in clang-22 revision `cea05e8` (`build/configure-linux.sh`) leaves
`LLVM_DEFAULT_TARGET_TRIPLE` unset. The native build sets it in
`build/build-native.sh`. A family-wide check needs a released Linux compiler
that satisfies the contract or a source decision about the Linux bootstrap.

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
