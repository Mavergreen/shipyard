# lexer-supported

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-host-tools.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:71 (3547–3550)

Binding: Finding:  lexer-supported: shell lexer recognizes listed command positions/prefixes, command -v query, ignores heredoc bodies/single-quoted multiline/comments/function header.

> - **It reads shell with a lexer, not a line regex.** A bare `(`, a path (`/usr/bin/lipo`), a prefix
>   (`sudo -u x`, `env A=1`, `command`, `exec`, `time`, `xargs`, bats' `run`), `VAR=value`, `$(`,
>   backticks, `case` patterns and `{ ...; }` all put a word at command position. `command -v tool` is a
>   query. A heredoc body, a multi-line single-quoted string, a comment and `name() {` are not calls.

### family-conventions-checked-not-just-written-down:72 (3551–3553)

Binding: Finding:  lexer-supported: known blind spots variable tool names, eval, Python subprocess, CMake and workflow run; ok output names last omission.

> - **Known blind spots:** a tool named through a variable (`"$LIPO"`), `eval`, a `.py` file's
>   `subprocess` calls (a `.py` is lexed as if it were shell), and `*.cmake` and workflow `run:` blocks,
>   which are not scripts. The check's ok line says the last one out loud.

### family-conventions-checked-not-just-written-down:73 (3554–3557)

Binding: Finding:  lexer-supported: documented false positives case patterns, spaced function definitions and shell-shaped Python lines require reword or macOS-only declaration.

> - **Known false positives:** a `case` pattern at the start of a line (`  otool)`, `  otool|lipo)`), a
>   function defined with a space (`otool () {`), and a `.py` line that merely happens to shape like
>   shell (`defaults = {...}`); each is fixed by rewording the line, or by declaring the file
>   macOS-only.

### family-conventions-checked-not-just-written-down:74 (3558–3560)

Binding: Finding:  lexer-supported: documented misses redirection prefix, certain case patterns/wrappers, nested default substitutions, find -exec.

> - **Known false negatives:** a redirection before the command (`2>/dev/null otool`), a `(a)`-style
>   case pattern, a prefix wrapper other than the ones listed above (`nice`, `timeout`, `env -u X`,
>   `xargs -n 1`), a `$(...)` inside a `${x:-...}` default, and `find ... -exec tool`.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
