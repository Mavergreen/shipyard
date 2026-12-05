# updater-flags

State: implemented by the shared CMake updater compiler guard. The portable
fixture checks the exact Clang 22 options, rejects unsupported families and
mismatched targets, and preserves the documented AppleClang transition. The
native fixture also verifies the resulting compile and link commands.

Existing or intended home: `MavericksSparkle.cmake`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### sparkle-updater:11 (2197–2200)

Binding: Finding: EXAMPLE compiler flags canonical sparkle-updater:10/:12: pinned clang target, no-default-config and lld, not a shell command to execute literally.

>   ```sh
>   -DCMAKE_OBJC_COMPILER="$CL/bin/clang" -DCMAKE_OBJC_COMPILER_TARGET=<arch>-apple-macos<floor>
>   -DCMAKE_OBJC_FLAGS=--no-default-config -DCMAKE_EXE_LINKER_FLAGS=-fuse-ld=lld
>   ```

### sparkle-updater:15 (2215–2220)

Binding: Finding: updater-flags: no-default-config, lld and target matching arch/floor; reject other LLVM clang and mismatched target; existing AppleClang transitional warning until migrated.

>   `mavericks_add_updater_app` gives the updater `--no-default-config` (clang22's `clang.cfg` would add
>   Recaulk and libc++ to it) and `-fuse-ld=lld`. Given one arch and a deployment target, it also gives it
>   `--target=<arch>-apple-macos<floor>`. So the updater's compile and link lines are the same on every
>   host. The function refuses any other LLVM clang, and a compiler target that disagrees with the
>   configure's arch and floor. An updater still configured with AppleClang builds as before, with a
>   warning naming this rule, until its product moves to clang22.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
