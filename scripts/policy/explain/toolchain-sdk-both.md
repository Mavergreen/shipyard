# toolchain-sdk-both

State: implemented for package and installed-prefix SDK dependency checks.
A merged Clang release with both SDKs remains pending.

Run `sh scripts/policy/toolchain-sdk-dependencies.sh --package PKG` on the
merged candidate, or use `--manifest FILE` on a staged manifest. The checker
requires both pinned SDK products in the unconditional dependency array and
uses the shared version comparator for their declared minimums.

On a host, use `--installed-prefix /usr/local/mavergreen` to inspect the same
manifest and verify both physically installed SDK products. The checker binds
the manifest identifiers and versions to their declared requirements and
reads `SDKSettings.json` under each pinned SDK directory. It performs no
installation. The current split clang22 manifest requires sdk10-9 and lacks
sdk11-3. The physical Mavericks host also lacks the `sdk11-3` product at its
current registered path. Compiler invocation and explicit target results are
covered separately by `explicit-target-complete`.

Add `--report` before the input mode to emit the `toolchain-sdk-both` verdict
and measured input digests. A package report binds the installer bytes and its
unique manifest. An installed-prefix report binds the compiler and SDK product
manifests and the settings read from each installed SDK. Exit 1 records a
measured violation. Exit 2 records an unreadable or unsupported input.

Contract: A toolchain installation requires sdk10-9 and sdk11-3 on every host, so explicit supported targets resolve floor and SDK without extra consumer flags.

Intended home: `scripts/mavergreen.sh`.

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
