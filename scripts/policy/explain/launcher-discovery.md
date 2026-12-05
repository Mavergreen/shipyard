# launcher-discovery

State: implemented by the native `--launcher cmake|ctest|cpack` operation in
`scripts/policy/shipyard-install-environment.sh`. It returns the absolute
installed launcher path after validating the prefix and link. The fixture
exercises discovery with a minimal non-login environment.

Existing or intended home: `scripts/shipyard-launcher.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:12 (164–168)

Binding: GUI/IDE/launchd use the absolute shared launcher path rather than a login-shell PATH or bundled foreign cmake.

>   Point **GUI/IDE tooling** (CLion, VS Code's CMake Tools, an Xcode wrapper) and launchd jobs at
>   `/usr/local/mavergreen/bin/shipyard-cmake`, by absolute path, as their CMake executable. They never
>   run a login shell, so `paths.d` does not reach them and a bare `shipyard-cmake` is not found; and an
>   IDE's bundled cmake is one of the ones the config refuses, a failure that surfaces as an
>   unexplained configure error inside the IDE.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
