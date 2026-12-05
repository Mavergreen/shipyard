# rosetta-none

State: the registered runtime observation covers direct archive executables.
The family-wide migration remains open.

Existing or intended home: `scripts/lib/host-arch.sh`. Tier: runtime.

Run `sh scripts/policy/archive-native-execution.sh ARCHIVE NEW_REPORT` for
a trusted archive. The scoped receipt binds the frozen archive
SHA256 and the observed host to each direct physical Mach-O executable that
starts from its extracted `bin/` tree. The x86_64 launch requires Darwin 13
with macOS 10.9 on Intel hardware. A native arm64 macOS process can exercise
the arm64 slice. The command preflights every selected executable before
launch, checks each program's verified bytes before calling `--version`, and
leaves scripts and symlinks outside this operation. A host outside the scope
reports a typed skip. Missing native executable slices report failures before
any program starts. Script descendants, producer builds and family debt
retirement remain outside this measured scope.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### rosetta-none-ci-included-x86-64-runs-on-10-9:2 (2464–2470)

Binding: Finding: rosetta-none: no new translated build/test on developer or CI Mac; x86_64 executes native 10.9 or VM guest.

> **The family is getting rid of Rosetta before Apple does.** macOS 28 removes it. The maintainer's
> rule: **no new use of Rosetta, in a build or in a test, on a developer's Mac or on a CI runner.**
> x86_64 code runs in exactly two places: natively on a 10.9 box, and in the mavericks-vm guest of the
> acceptance job (see "Acceptance on real 10.9", below), which is the family's high-fidelity on-target
> test. A translated run on an arm64 runner is lower fidelity than either: it is not 10.9's kernel,
> libSystem or frameworks, so it proves less than the guest does and adds a dependency the family is
> removing.

### rosetta-none-ci-included-x86-64-runs-on-10-9:4 (2477–2482)

Binding: Finding: rosetta-none: hardware sysctl hw.optional.arm64, not execution probe or uname, detects translated Apple Silicon; Darwin absence means Intel, Linux skips Mach-O execution.

> **A test decides "cannot execute x86_64 here" from the host's CPU, never by trying.** GitHub's arm64
> macOS runners have Rosetta installed, so a probe that runs the binary and SKIPs on "Bad CPU type"
> silently runs it translated there. Ask the hardware: `sysctl -n hw.optional.arm64` is `1` on Apple
> Silicon, including inside a translated process, whose `uname -m` says `x86_64`. The sysctl is absent
> on 10.9 and on Intel Macs, so absent on Darwin means a native x86_64 host; off Darwin (a Linux job),
> nothing executes a Mach-O, so the executing half SKIPs there too.

### rosetta-none-ci-included-x86-64-runs-on-10-9:7 (2501–2503)

Binding: Finding: rosetta-none: inventory every family declaration; once empty change undeclared-only gate into hard failure for any use.

> **Inventory:** list every declaration family-wide with `grep -h '^- rosetta:' */INGREDIENTS.md` across
> the family's checkouts, or read check 25's output. When the inventory is empty, make any Rosetta use a
> hard failure, not just an undeclared one.

### rosetta-none-ci-included-x86-64-runs-on-10-9:8 (2505–2505)

Binding: Finding: rosetta-none: native 10.9 leg does not use Rosetta.

> **Parity:** the native 10.9 leg never uses Rosetta, because it already targets and runs x86_64.

### family-conventions-checked-not-just-written-down:32 (3417–3417)

Binding: Finding:  rosetta-none: check25 tracks spelled uses even quoted outside comments across scripts/workflows/tests, requires matching path exception; preserve listed misses and no test exemption.

> | **25.** A tracked `*.sh`, `*.yml`, `*.yaml`, `*.cmake`, `CMakeLists.txt` or `*.bats` file, `tests/` included, whose content — outside a whole comment line or a trailing ` #…` remark — contains `arch -x86_64`, `arch -arch x86_64`, `/usr/bin/arch -x86_64` or `softwareupdate --install-rosetta`, carries a matching `rosetta:<path>` deviation | The family is retiring Rosetta (see "Rosetta", above) — an undeclared use is invisible until someone has to sweep every repo by hand the day macOS 28 ships. There is no exemption for `tests/`: a test that still runs the shipped x86_64 product under Rosetta runs translated, so it needs a declaration until it moves to the acceptance job. This is a text match, not a command-position check like 23's: a quoted MENTION on an otherwise-unrelated line (`echo "… arch -x86_64 …"`) still counts, because excluding quotes reliably is not practical in BWK awk/sed. **Known limits:** `arch -e VAR=… -x86_64` (something between `arch` and its flag) and `arch "-x86_64"` (the flag itself quoted) are both invisible, since the match needs the literal flag text directly after `arch`; so is a build that runs an x86_64 binary it built earlier some other way (an Apple Silicon build whose `make` just executes x86_64 host tools it compiled). Both still need a declaration and rely on it alone, not on being caught |

`check-standalone-archive.sh --run` starts archive programs only when the
measured hardware and process architecture agree. It preserves static checks
on other hosts and blocks on an unreadable Darwin hardware query. Before
starting any entries, it checks the executable slices of Mach-O files in
`bin/`, including files reached through the archive's links. The host fixture
covers a translated shell, and the archive fixture rejects a filename whose
program lacks a native executable slice.

The family gate also reads literal command arguments in shell sources, workflow
steps and supported CMake invocations. It detects quoted translator options
and architecture options after `arch -e` or `arch -u`, using the same path
declaration required by check 25. The source check cannot establish which host
runs an indirectly invoked binary or that every family declaration has been
retired.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
