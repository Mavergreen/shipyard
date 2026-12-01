# clang22-every-host

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `MavericksToolchain.cmake`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `the-compiler-clang22-on-every-host:1` (lines 270–270): ## The compiler: clang22 on every host
- `the-compiler-clang22-on-every-host:2` (lines 272–281): **Products build with clang22 on every host, and nothing a build needs comes from the Command Line Tools.** `fetch_clang22.sh` gives the host's clang22: the pinned Linux archive at `/usr/local/mavergreen/clang22` on Linux, `clang22-cross` o
- `the-compiler-clang22-on-every-host:3` (lines 283–288): **Linux's C++ library is built, not shipped.** clang22's Linux archive carries a libc++ for Darwin targets only, so a Linux build's own host tools (Rust's `LINUX_HOST_CXX`) take `fetch_host_libcxx.sh PIN_DIR CLANG22_PREFIX`: static `libc++.
- `the-compiler-clang22-on-every-host:4` (lines 290–293): **Apple's clang is a declared deviation, never a default.** `/usr/bin/clang`, AppleClang, or a configure that keeps `RequireAppleClang`, is allowed only where clang22 cannot do the job. Its comment names that reason and the shared fix that 

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
