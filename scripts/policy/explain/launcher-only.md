# launcher-only

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/shipyard-launcher.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `shipyard-consume-its-facilities-never-hand-roll-them:10` (lines 141–148): **Configure, test and package with `shipyard-cmake` / `shipyard-ctest` / `shipyard-cpack`** — in workflows and in `build/*.sh` alike. These POSIX sh launchers exec the sibling cmake product's tools. `shipyard-cmake` appends shipyard's prefi
- `family-conventions-checked-not-just-written-down:28` (lines 3381–3381): | **18.** No plain `cmake` / `ctest` / `cpack` at command position — in workflow `run:` bodies or in committed `*.sh` outside `tests/` | `MavericksShipyardConfig.cmake` refuses foreign or too-old cmakes on macOS; this finds the call in the 
- `family-conventions-checked-not-just-written-down:63` (lines 3508–3508): **Check 18** reads **lines, not shell syntax**, so know its edges before you write around it:
- `family-conventions-checked-not-just-written-down:64` (lines 3510–3513): - **Not *treated* as a call:** a whole comment line, and a bare `(` before the command. A comment genuinely is not a call; the bare `(` is a **deliberate blind spot** — it is what lets `echo "not built (cmake --build <dir>)"` through, which
- `family-conventions-checked-not-just-written-down:65` (lines 3514–3518): - **Still a call, even in a quoted string or a heredoc:** anything with `;`, `&&`/`|` or a backtick immediately before the command. `echo "to rebuild: cmake -S . -B b; cmake --build b"` and an ordinary ``usage() { cat <<EOF … EOF }`` block 
- `family-conventions-checked-not-just-written-down:66` (lines 3519–3524): - **Known false negatives**, all deliberate, because widening would flag far more prose than calls: a bare subshell (`(cmake -S . -B x)`, the cost of the blind spot above), a path (`/usr/local/bin/cmake`), a variable (`"$CMAKE"`), and anyth
- `family-conventions-checked-not-just-written-down:67` (lines 3526–3535): **Check 22** is `check-host-tools.sh`. It scans the **whole tracked tree**, `tests/` included: every `*.sh`, `*.bats`, `*.bash` and `*.py`, every file tracked executable, and every file starting `#!`. Those three shapes are exactly where ch
- `family-conventions-checked-not-just-written-down:68` (lines 3537–3539): - **Declare in the header**, meaning after any `#!` and before the first line of code, exactly one of `# platform: host-agnostic` or `# platform: macOS-only -- <why>`. The reason is required. A declaration further down does not count, and t
- `family-conventions-checked-not-just-written-down:69` (lines 3540–3543): - **A host-agnostic file may not run** any of `otool lipo sw_vers installer pkgutil pkgbuild productbuild codesign xcrun plutil hdiutil sips defaults launchctl softwareupdate system_profiler diskutil PlistBuddy` at command position. Extend 
- `family-conventions-checked-not-just-written-down:70` (lines 3544–3546): - **A guarded call** in a host-agnostic file carries `# platform: guarded macOS-only call -- <the guard>` on the line directly above it. The comment covers that one line only: not the next one, and not across a blank line.
- `family-conventions-checked-not-just-written-down:71` (lines 3547–3550): - **It reads shell with a lexer, not a line regex.** A bare `(`, a path (`/usr/bin/lipo`), a prefix (`sudo -u x`, `env A=1`, `command`, `exec`, `time`, `xargs`, bats' `run`), `VAR=value`, `$(`, backticks, `case` patterns and `{ ...; }` all 
- `family-conventions-checked-not-just-written-down:72` (lines 3551–3553): - **Known blind spots:** a tool named through a variable (`"$LIPO"`), `eval`, a `.py` file's `subprocess` calls (a `.py` is lexed as if it were shell), and `*.cmake` and workflow `run:` blocks, which are not scripts. The check's ok line say
- `family-conventions-checked-not-just-written-down:73` (lines 3554–3557): - **Known false positives:** a `case` pattern at the start of a line (` otool)`, ` otool|lipo)`), a function defined with a space (`otool () {`), and a `.py` line that merely happens to shape like shell (`defaults = {...}`); each is fixed b
- `family-conventions-checked-not-just-written-down:74` (lines 3558–3560): - **Known false negatives:** a redirection before the command (`2>/dev/null otool`), a `(a)`-style case pattern, a prefix wrapper other than the ones listed above (`nice`, `timeout`, `env -u X`, `xargs -n 1`), a `$(...)` inside a `${x:-...}
- `family-conventions-checked-not-just-written-down:75` (lines 3561–3562): - **`--strict-host` cannot see a host-agnostic suite that skips PART of itself internally** without exiting 77 or using bats' `# skip`.
- `family-conventions-checked-not-just-written-down:76` (lines 3563–3565): - **Opt-in by declaring.** A repo where no script declares a host passes and prints that it has not adopted the split. `--required` makes that a failure. shipyard's own test suite runs it that way, so shipyard cannot quietly un-adopt.

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
