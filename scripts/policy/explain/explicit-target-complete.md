# explicit-target-complete

State: implemented for explicit Clang C and C++ targets in a selected compiler prefix.

Run `sh scripts/policy/clang-explicit-target.sh CLANG_PREFIX`. It compiles and
links generated C and C++ probes for the two pinned architecture targets.
The target is the only toolchain flag supplied, and ambient deployment or
SDK variables are cleared. Each output must be one Mach-O executable slice
with the requested architecture and the pinned SDK and deployment floor.
The report carries the checksums of the successfully measured outputs.
The linked probes are inspected without being launched.

The published Clang `22.1.8-mavericks.37` native Mavericks prefix passes
both x86_64 probes and fails both explicit arm64 targets. Its cfg retains
the 10.9 SDK and the C driver lacks that backend. The merged release and
other toolchain entry points still need their own compiler evidence.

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
