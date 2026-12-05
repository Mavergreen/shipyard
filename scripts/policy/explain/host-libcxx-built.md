# host-libcxx-built

State: implemented by `scripts/fetch_host_libcxx.sh` for x86_64 Linux.

The operation checks both selected compiler banners against the pinned LLVM
source version before returning a prefix. It verifies the downloaded source
archive's SHA-256 before building static PIC libc++ and libc++abi and only
publishes a complete prefix. Cache reuse requires the same source identity.

The native fixture checks mismatched identities and cache locking. The Linux
fixture builds both libraries with the actual pinned clang22 and links them
into an ELF shared object.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-compiler-clang22-on-every-host:3 (288–293)

Binding: Finding: host-libcxx-built: build static host libc++/libc++abi from matched pinned llvm source with clang22, cache and reject version mismatch; revisit when Linux archive ships it.

> **Linux's C++ library is built, not shipped.** clang22's Linux archive carries a libc++ for Darwin
> targets only, so a Linux build's own host tools (Rust's `LINUX_HOST_CXX`) take
> `fetch_host_libcxx.sh PIN_DIR CLANG22_PREFIX`: static `libc++.a` and `libc++abi.a` built by that clang22
> from the llvm-project release it is built from (`components/clang22/llvm-project`: `<LLVM version>
> <sha256 of llvm-project-<version>.src.tar.xz>`; it refuses a clang22 of another LLVM version), cached. It
> exits when clang22's Linux archive ships a libc++ for Linux targets.

Review the operation when the compiler release supplies matching host libraries.
