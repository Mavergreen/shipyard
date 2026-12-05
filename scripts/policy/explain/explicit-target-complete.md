# explicit-target-complete

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/lipo-merge-tree.sh`. Tier: artifact.

The released Clang `22.1.8-mavericks.37` native C and C++ drivers on 10.9.5 select
the 10.9 SDK and produce x86_64 executables with a 10.9 floor, both by default
and with `--target=x86_64-apple-macos10.9`. With `--target=arm64-apple-macos11`
the same drivers retain the 10.9 SDK from their cfgs. C reports the missing
AArch64 backend and C++ rejects the SDK headers. This split release leaves the
explicit arm64 target path to the shared toolchain flags.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-toolchain-one-product-default-target-10-9-x86-64:3 (308–313)

Binding: Finding: explicit-target-complete: target sets floor/SDK without extra flags on every host after merge; arm64-cxx-header-floor for temporary flags, host arm64 11.0 with SDK 11.3; requires-on-host or NEW toolchain-sdk-both: sdk10-9 and sdk11-3 required on all hosts.

> **A merged toolchain's explicit target works with no extra flags on every host.**
> `clang --target=arm64-apple-macos11` (and each family's equivalent) takes its floor and SDK from the
> arch it names. Until clang-22 merges, shipyard still passes arm64 its own flags (`--no-default-config`,
> `ld64.lld` and the 11.3 SDK's libc++ headers; see "SDK pinning"). On Apple Silicon "the
> host" means arm64 at 11.0 with the 11.3 SDK, the family's arm64, never the running macOS with Xcode's
> SDK. So a toolchain requires `sdk10-9` and `sdk11-3` on every host.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
