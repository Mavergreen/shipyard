# launcher-only

State: implemented in the product checkout gate for literal CMake-family commands in
tracked shipping shell files and typed executable shell workflow steps. Known
non-Apple workflow runners retain their direct-tool allowance. The runner
checks actual command positions and preserves scoped `shipyard-cmake-only`
deviations. Launcher installation, binary pairing and variable-selected tools
have separate runtime authorities.

Ordinary Check 18 and strict checkout share the command parser for tracked
shell files in their authored scope. Both recognize literal executable paths,
subshell command positions and recognized prefixes. Quoted help text and
heredoc bodies do not count as commands. A variable-selected executable has
no literal verb to verify.

Ordinary Check 18 retains its line matcher for workflow run blocks. It can
flag text after shell separators in those blocks. Strict checkout interprets
supported typed shell blocks with the command parser. Both use the shared
workflow reader and preserve the known non-Apple runner allowance.

On Apple hosts, a configure that loads `MavericksShipyard` separately
checks the running CMake executable and minimum version. That guard
does not cover an install-only command or a configure that never
loads the package. The Linux package load does not require a paired
CMake installation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:4 (81–85)

Binding: Example independently prescribes install@v1 and the shared configure/build/test launchers on Linux; it is not a duplicate of secret configuration.

>   ```yaml
>   - uses: Mavergreen/shipyard/.github/actions/install@v1
>   - run: shipyard-cmake --preset x86_64 && shipyard-cmake --build --preset x86_64
>   - run: shipyard-ctest --preset x86_64
>   ```

### shipyard-consume-its-facilities-never-hand-roll-them:5 (87–100)

Binding: Prerequisites/failures belong to the shared action; package/tree parity excludes updater; PATH and environment point into that prefix; shared compiler defaults forbid bespoke flags or recursion; fallback and revisit triggers are scoped.

>   On Linux install@v1 first checks every tool shipyard and a build need
>   (`linux-prerequisites.sh`: cmake, make, curl, git, tar, gzip, cpio, xz, python3 with PyYAML, CA
>   certificates), installing the missing ones with apt as root or under `sudo -n`, else failing once
>   naming them all. So no product keeps an apt list for shipyard. It then lays down the pkg's own
>   `/usr/local/mavergreen/shipyard` from the ref you pinned, staged as the pkg is
>   (`stage-shipyard-prefix.sh`, `package-pkg.sh --tree-only`; a test holds the trees equal, less the
>   updater), links the launchers into `/usr/local/mavergreen/bin` on `PATH`, and points
>   `SHIPYARD_SCRIPTS` and `MavericksShipyard_DIR` into it. There the launchers run the host's
>   `cmake` (a consumer's stand-in `cmake` must not exec `shipyard-cmake`: the launcher refuses the
>   loop), and the toolchain file gives every compiler not named the pinned clang22 with its
>   `ld64.lld`. Never hand-roll `-DCMAKE_TOOLCHAIN_FILE`/`-DCMAKE_C_COMPILER` on Linux. Without root,
>   `sudo -n` or a writable `/usr/local/mavergreen`, the prefix is `~/.local/mavergreen/shipyard`, said
>   on stderr. Revisit when the cmake product ships a Linux build, or a family Linux build needs a
>   tool the list lacks (add it there, not to the product).

### shipyard-consume-its-facilities-never-hand-roll-them:10 (146–153)

Binding: Use launchers everywhere; append installed prefix after developer entries, enforce paired/minimum cmake on macOS only, retain compatibility links and give a missing-product hint.

>   **Configure, test and package with `shipyard-cmake` / `shipyard-ctest` / `shipyard-cpack`** — in
>   workflows and in `build/*.sh` alike. These POSIX sh launchers exec the sibling cmake product's tools.
>   `shipyard-cmake` appends shipyard's prefix to `CMAKE_PREFIX_PATH`, after the developer's entries.
>   On macOS, `MavericksShipyardConfig.cmake` accepts only a cmake product paired with a shipyard
>   (`<prefix>/cmake/bin/cmake` beside `<prefix>/shipyard/bin/shipyard-cmake`) at or above the
>   pinned upstream version. Foreign and older cmakes are refused by name. Linux skips this refusal.
>   Compatibility links at `shipyard/bin/{cmake,ctest,cpack}` keep existing build directories
>   regenerating. A missing cmake product produces an installation hint, not a dangling farm link.

### family-conventions-checked-not-just-written-down:28 (3413–3413)

Binding: Finding:  launcher-only: check18 no bare cmake/ctest/cpack command in workflow run and tracked non-test shell.

> | **18.** No plain `cmake` / `ctest` / `cpack` at command position — in workflow `run:` bodies or in committed `*.sh` outside `tests/` | `MavericksShipyardConfig.cmake` refuses foreign or too-old cmakes on macOS; this finds the call in the PR instead of in the release. `tests/` is excluded because fixtures quote the command on purpose |

### family-conventions-checked-not-just-written-down:64 (3542–3545)

Binding: Finding:  launcher-only: line checker ignores whole comments and bare parenthesis; real bare-subshell call is known false negative, not permission.

> - **Not *treated* as a call:** a whole comment line, and a bare `(` before the command. A comment
>   genuinely is not a call; the bare `(` is a **deliberate blind spot** — it is what lets
>   `echo "not built (cmake --build <dir>)"` through, which was the only hit in three compliant files.
>   The cost is that a real `(cmake -S . -B x)` subshell is missed too; see the false negatives below.

### family-conventions-checked-not-just-written-down:65 (3546–3550)

Binding: Finding:  launcher-only: semicolon/&&/pipe/backtick forms are matched even quoted/heredoc, yielding false positives; reword as comment or declare scoped exception.

> - **Still a call, even in a quoted string or a heredoc:** anything with `;`, `&&`/`|` or a backtick
>   immediately before the command. `echo "to rebuild: cmake -S . -B b; cmake --build b"` and an
>   ordinary ``usage() { cat <<EOF … EOF }`` block listing commands both **fail the gate**. Telling
>   those from a real call needs a shell parser. Write such prose as a `#` comment, or declare a
>   `shipyard-cmake-only:<path>` deviation with the reason.

### family-conventions-checked-not-just-written-down:66 (3551–3556)

Binding: Finding:  launcher-only: bare subshell, path, variable and prefix-command forms are known misses; config refusal provides later protection, do not claim static coverage.

> - **Known false negatives**, all deliberate, because widening would flag far more prose than calls:
>   a bare subshell (`(cmake -S . -B x)`, the cost of the blind spot above), a path
>   (`/usr/local/bin/cmake`), a variable (`"$CMAKE"`), and anything behind a prefix command —
>   `sudo cmake`, `env FOO=1 cmake`, `command cmake`, `xcrun cmake`, `time cmake`. Each is still caught
>   at configure time, where the config refuses the foreign cmake by name however it was spelled. The
>   gate moves the common case earlier; it is not the only thing standing there.

### new-project-checklist:17 (3876–3877)

Binding: Finding:  launcher-only/no-cmake-user-registry: use shipyard cmake/ctest/cpack in workflows/build scripts and never read ~/.cmake/packages.

> 12. Use `shipyard-cmake` / `shipyard-ctest` / `shipyard-cpack` everywhere — workflows and `build/*.sh`.
>    No plain `cmake`, and nothing that reads `~/.cmake/packages`; both are gate failures.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
