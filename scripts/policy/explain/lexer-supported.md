# lexer-supported

State: implemented through the shared host tools audit.

Runner: `scripts/policy/host-tools-declarations.sh`. Tier: operation.

From a checkout, run `sh PATH_TO_SHIPYARD/scripts/policy/host-tools-declarations.sh --required`
to audit the tracked scripts. The lexer recognizes a bare
opening parenthesis, a command path, assignment prefixes, command
substitution, backticks, case arms and brace groups. Tested command
prefixes include `sudo -u`, `env NAME=value`, `command`, `exec`,
`time`, `xargs` and Bats `run`. It recognizes `command -v` as a
query and skips comments, multiline single-quoted strings, heredoc
payload and an unspaced function header such as `name() {`. A guarded call needs a
named guard on the immediately preceding line.

Evidence: `tests/check-host-tools-test.sh` exercises the command cases
through the actual audit and covers guard text, blank lines and interposed
comments. The supported shell forms and remaining parser limits are listed
in the source context.

The host-tools audit includes tracked Python files in its shell scanner.
Variable-selected commands, strings passed to `eval`, and Python subprocess
calls can escape those checks. The audit does not parse CMake or workflow
syntax. Ordinary CMake and workflow files are outside the script scan, as
the success summary reports. A tracked executable is still a script input
even when its extension is `.cmake`.

Simple case labels and their alternatives are patterns. Direct commands in
parenthesized case arms and substitutions inside double-quoted defaults are
recognized in the measured forms. Spaced function headers and shell-shaped
Python can still look like commands. Reword the line or declare a genuinely
Mac-only file macOS-only. Leading redirections, unquoted defaults with
substitutions, and find's `-exec` arguments remain lexer limits. Measured
wrapper misses include `nice otool`, `timeout 1 otool`, `env -u X otool`
and `xargs -n 1 otool`. The quotations for source units 73 and 74
below preserve the historical descriptions.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:71 (3579–3582)

Binding: Finding:  lexer-supported: shell lexer recognizes listed command positions/prefixes, command -v query, ignores heredoc bodies/single-quoted multiline/comments/function header.

> - **It reads shell with a lexer, not a line regex.** A bare `(`, a path (`/usr/bin/lipo`), a prefix
>   (`sudo -u x`, `env A=1`, `command`, `exec`, `time`, `xargs`, bats' `run`), `VAR=value`, `$(`,
>   backticks, `case` patterns and `{ ...; }` all put a word at command position. `command -v tool` is a
>   query. A heredoc body, a multi-line single-quoted string, a comment and `name() {` are not calls.

### family-conventions-checked-not-just-written-down:72 (3583–3585)

Binding: Finding:  lexer-supported: known blind spots variable tool names, eval, Python subprocess, CMake and workflow run; ok output names last omission.

> - **Known blind spots:** a tool named through a variable (`"$LIPO"`), `eval`, a `.py` file's
>   `subprocess` calls (a `.py` is lexed as if it were shell), and `*.cmake` and workflow `run:` blocks,
>   which are not scripts. The check's ok line says the last one out loud.

### family-conventions-checked-not-just-written-down:73 (3586–3589)

Binding: Finding:  lexer-supported: documented false positives case patterns, spaced function definitions and shell-shaped Python lines require reword or macOS-only declaration.

> - **Known false positives:** a `case` pattern at the start of a line (`  otool)`, `  otool|lipo)`), a
>   function defined with a space (`otool () {`), and a `.py` line that merely happens to shape like
>   shell (`defaults = {...}`); each is fixed by rewording the line, or by declaring the file
>   macOS-only.

### family-conventions-checked-not-just-written-down:74 (3590–3592)

Binding: Finding:  lexer-supported: documented misses redirection prefix, certain case patterns/wrappers, nested default substitutions, find -exec.

> - **Known false negatives:** a redirection before the command (`2>/dev/null otool`), a `(a)`-style
>   case pattern, a prefix wrapper other than the ones listed above (`nice`, `timeout`, `env -u X`,
>   `xargs -n 1`), a `$(...)` inside a `${x:-...}` default, and `find ... -exec tool`.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
