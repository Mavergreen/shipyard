# host-tools-declared

State: implemented in the family host declaration gate.

The gate inventories scripts across the checkout even when invoked in a
subdirectory. When the repository has adopted host declarations, each applicable
script must have one valid header and host-agnostic scripts must guard macOS-only
commands. UTF-8 paths are inspected. File names the line protocol cannot represent
block the measurement. The fixture covers opt-in, template and vendored
exclusions, malformed declarations, and guarded commands.

The ordinary audit reports an unadopted checkout when no applicable tracked
script declares an accepted host. It succeeds in that case. Pass `--required`
to make missing adoption a failure. Shipyard's strict Linux test workflow
runs the suite that applies `--required` to Shipyard's own checkout.

The scanner selects tracked `.sh`, `.bats`, `.bash` and `.py` files
and tracked files with a shebang, including tests. A tracked executable
without those markers qualifies after the NUL-byte filter. Verified
vendor trees, the template directory, and byte-identical copies with
the matching basename are excluded. Check 17 separately checks that a
tracked `msc.sh` copy retains the canonical bytes and host header.
The base component emitter fills `@MAVERGREEN_VERSION@` in
`base-postinstall.sh` before the script is used. The annotation for a guarded macOS-only call belongs on the
line immediately above it and names the guard. The audit checks that
annotation. Executing the guarded path provides runtime evidence.

The host-tools suite requires a finding for each supported macOS-only
command in an otherwise host-agnostic file without guard annotations.
It covers `otool`, `lipo`, `sw_vers`, `installer`, `pkgutil`,
`pkgbuild`, `productbuild`, `codesign`, `xcrun`, `plutil`,
`hdiutil`, `sips`, `defaults`, `launchctl`, `softwareupdate`,
`system_profiler`, `diskutil` and `PlistBuddy`. Removing any of
these names from command recognition fails that suite. A Linux
runtime test can also reveal a missed call by executing its path.

The source-unit quotations for 29, 67 and 69 below retain the older wording.
The numbered Check 22 was introduced after tools such as `otool` and `sw_vers`
escaped the existing shell portability check and failed on Linux. On a product
checkout with a canonical release workflow, the ordinary family gate invokes
this audit. The shared family conventions workflow calls that same gate.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:29 (3414–3414)

Binding: Finding:  host-tools-declared: check22 opt-in on any declaration; all tracked scripts host header, host-agnostic calls no Mac-only tools, undeclared fails.

> | **22.** Every tracked script declares its host in its header — `# platform: host-agnostic` or `# platform: macOS-only -- <why>` — and a host-agnostic one runs no macOS-only tool at command position (`check-host-tools.sh`); **opt-in**, in a repo where at least one script declares | Nothing stopped a script that a Linux job depends on from growing an `otool` or `sw_vers`: it passed every gate and broke on the runner. `check-shell-portability.sh` cannot see it — flawless POSIX sh can still call `lipo`. An undeclared script **fails** rather than defaulting to host-agnostic, because a default makes the gate silently incomplete. Opt-in, like 15, so `@v1` reaching fourteen consumers reddens none of them |

### family-conventions-checked-not-just-written-down:67 (3558–3567)

Binding: Finding:  host-tools-declared: scans tracked sh/bats/bash/py, executable or shebang including tests; binary executable with NUL no shebang excluded, template and byte-identical copies excluded.

> **Check 22** is `check-host-tools.sh`. It scans the **whole tracked tree**, `tests/` included: every
> `*.sh`, `*.bats`, `*.bash` and `*.py`, every file tracked executable, and every file starting `#!`.
> Those three shapes are exactly where check 18 is blind. A tracked executable with no `#!` that holds
> a NUL byte is compiled, not a script (drydock's Mach-O test fixture), and is not scanned: it can
> carry no declaration. `scripts/templates/` is skipped, because
> check 17 byte-compares `msc.sh` there against other repos (the other template, `base-postinstall.sh`,
> is a template `build-base-component.sh` renders, filling in `@MAVERGREEN_VERSION@`, and never runs
> as itself), and so is any OTHER tracked file that is byte-identical to a template there -- a consumer's own copy of it
> (`build/msc.sh`, e.g.), which check 17 requires to stay byte-identical and which therefore cannot
> carry its own declaration.

### family-conventions-checked-not-just-written-down:68 (3569–3571)

Binding: Finding:  host-tools-declared: exactly one header host-agnostic or macOS-only reason after shebang before code; late/missing declaration fails.

> - **Declare in the header**, meaning after any `#!` and before the first line of code, exactly one of
>   `# platform: host-agnostic` or `# platform: macOS-only -- <why>`. The reason is required. A
>   declaration further down does not count, and the check says so.

### family-conventions-checked-not-just-written-down:69 (3572–3575)

Binding: Finding:  host-tools-declared: host-agnostic files cannot call listed macOS tools at command position, extend rather than trim list.

> - **A host-agnostic file may not run** any of `otool lipo sw_vers installer pkgutil pkgbuild productbuild
>   codesign xcrun plutil hdiutil sips defaults launchctl softwareupdate system_profiler diskutil
>   PlistBuddy` at command position. Extend that list, never trim it. A tool that slips through is caught
>   when shipyard's Linux job fails, which is why the job exists.

### family-conventions-checked-not-just-written-down:76 (3595–3597)

Binding: Finding:  host-tools-declared/self-tooling-tested: opt-in if any script declares, otherwise print unadopted; --required fails unadopted and shipyard uses it.

> - **Opt-in by declaring.** A repo where no script declares a host passes and prints that it has not
>   adopted the split. `--required` makes that a failure. shipyard's own test suite runs it that way, so
>   shipyard cannot quietly un-adopt.

### running-a-repo-s-tests:5 (3679–3685)

Binding: Finding:  host-tools-declared/skip-accounted: macOS-only header skips off host; strict-host all declared, host-agnostic skip fails and at least one runs, incompatible ctest preset.

> - **A test declares where it can run** (check 22's header line). One declared `# platform: macOS-only --
>   <why>` is not run off macOS: the runner prints `SKIP <file> (macOS-only)` instead.
>   `run-repo-tests.sh --strict-host` is for a job whose purpose is proving the host-agnostic half works
>   on its host, as shipyard's Linux job does. Under it, every test must declare. A host-agnostic test
>   that skips, whether by exit 77 or a bats `# skip`, **fails**, because "needs a Mac" is already
>   declared and any other skip means broken. A run that ran no host-agnostic test fails too. It cannot be
>   combined with a ctest preset.
