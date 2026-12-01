# host-libcxx-built

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `MavericksToolchain.cmake`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-compiler-clang22-on-every-host:3 (283–288)

Binding: Finding: host-libcxx-built: build static host libc++/libc++abi from matched pinned llvm source with clang22, cache and reject version mismatch; revisit when Linux archive ships it.

> **Linux's C++ library is built, not shipped.** clang22's Linux archive carries a libc++ for Darwin
> targets only, so a Linux build's own host tools (Rust's `LINUX_HOST_CXX`) take
> `fetch_host_libcxx.sh PIN_DIR CLANG22_PREFIX`: static `libc++.a` and `libc++abi.a` built by that clang22
> from the llvm-project release it is built from (`components/clang22/llvm-project`: `<LLVM version>
> <sha256 of llvm-project-<version>.src.tar.xz>`; it refuses a clang22 of another LLVM version), cached. It
> exits when clang22's Linux archive ships a libc++ for Linux targets.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
