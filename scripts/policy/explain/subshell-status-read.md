# subshell-status-read

State: implemented in checkout policy.

`shipyard-check` analyzes tracked authored shell scripts and the guest scripts
selected by the structured workflow model. It reports unread subshell and
arithmetic-command statuses, exact-path grandfathering, and inline exceptions
with reasons. Unsupported syntax blocks the check and names the related source.
A literal `$?` in a quoted message leaves the preceding status unread.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:24 (3409–3409)

Binding: Finding:  portable-shell/subshell-status-read: check10 rejects unsupported 10.9 shell constructs and unread subshell statuses in tracked scripts and guest run/prepare.

> | **10.** No shell construct the 10.9 base system lacks, and no `( … )` subshell whose status nothing reads, in tracked scripts and in the guest steps' `run:`/`prepare:` text (`check-shell-portability.sh`; see "A subshell's failure must be read") | These are invisible to CI by construction: they work on the runner and fail on the platform every repo here targets, so the machine that would catch them is the one machine CI never uses. shipyard shipped two (`sort -V`, a bare `mktemp -d`) and reached all seven repos through `@v1` before anyone noticed — one of them turning release notes silently empty rather than erroring |

### running-a-repo-s-tests:8 (3695–3714)

Binding: Finding:  subshell-status-read: check unread subshell failures in tracked scripts/bats and guest run/prepare; 10.9 bash 3.2 errexit failure cases, distinguish single && chain || exit from sequences requiring next-line $? because || disables errexit inside; grandfather per path and retain revisit triggers.

> - **A subshell's failure must be read, or 10.9 ignores it.** 10.9's `/bin/sh` is Apple's bash
>   3.2.53. Under `-e` it does not stop when a `( … )` subshell or a `(( ))` command fails and nothing
>   reads its status, and no ERR trap fires: at the top level, redirected, as the last item of an `&&`
>   or `||` list or of a pipeline, and inside an `if`/`for`/`while`/`case` body, a `{ }` group or a
>   function unless it is the function's last command. bash 4.0 and later, and Apple's patched
>   3.2.57 on modern macOS, stop on every one, so no Linux or modern-macOS run can show it; swift's
>   release gate in the guest discarded its verdict three runs running. `check-shell-portability.sh`
>   refuses such a subshell in every tracked `*.sh` and `*.bats` and in the `run:`/`prepare:` text
>   of every step that runs in the guest (`uses: Mavergreen/mavericks-vm`, or `shell: mavericks`).
>   It passes one that is followed by `||`, `&&`, `|` or `&`, is an `if`/`while`/`until` condition
>   or negated, is followed by a command that reads `$?`, is a function's body or last command, or
>   is the last command of a subshell, a `$( )` or the script. The fix: end it `|| exit 1`
>   (`|| return 1` in a function) when its body is one `&&` chain of commands. When the body is a
>   sequence that relies on `-e`, add `[ $? -eq 0 ] || exit 1` on the next line instead, because an
>   `||` after a subshell switches `-e` off inside it on every shell (`( false; echo x ) || exit 1`
>   prints `x` and exits 0). Ordinary `run:` steps are not read: a GitHub runner's bash is 4 or
>   later and runs them `-e -o pipefail`, and the family has no 10.9 runner. Findings that predate
>   the rule are grandfathered per path (`unchecked-subshell <repo> <path>`, below) and warn.
>   **Revisit when** the 10.9 guest's `/bin/sh` is no longer Apple's bash 3.2.53, or a masked failure
>   turns up in something the check lets through.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
